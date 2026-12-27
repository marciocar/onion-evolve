#!/usr/bin/env bash
# ===========================================================================
# decide-census.sh — o MEDIDOR da peça 3 do /meta:decide.
#
# Responde por medição o que a sessão responderia de memória quando o maestro pergunta "o que está
# em voo e o que é decisão minha?": os FIOS EM VOO deste repo, um por linha, com a origem citável.
#   checkpoint  meta.x_drive_checkpoint: pending nos grafos rastreados (o P0.5 do /meta:drive: bloqueia)
#   merge       PRs abertos e o estado dos checks (via `gh`; falha do gh vira AVISO NOMEADO, nunca lista vazia)
#   seal        nós decision/question `open` que (a) o texto passado em --cite CITA por id, (b) casam
#               TODOS os termos de --theme, ou (c) tiveram id/label/narrative tocados na janela
#               (--window dias, default 7: diff entre o último commit antes da janela e a árvore de
#               trabalho). Só as linhas de SENTIDO contam: migração em massa toca o bloco de todo nó.
#               Cada linha seal traz QUEM CHEGA por aresta (opções às vezes são nós vizinhos), e o id
#               citado que não está na fila (inexistente ou já fechado) vira AVISO nomeado.
#   thread      worktrees do repo com arquivo não commitado ou commit não empurrado (ou prunable)
#   triage      itens de 1º nível em docs/evolution/{inbox,inbound,kg-inbox} (fora README e `_*`)
#   merge alheio  com --foreign-repo <dono/nome> (repetível): os PRs abertos DAQUELE repo, que a sessão
#               não mergeia (a trava de merge veta `gh pr merge`, inclusive com -R) — é do maestro com `!`
#   access      o gh que falha por CREDENCIAL vira linha, não só aviso: o conserto é um login interativo
#   signal      sinais da campainha SEM ACK neste repo (o leitor doorbell-state.py do co-evolution, achado AO LADO
#               deste medidor, em ../utils/co-evolution/; a cópia do censo que viaja sem ele diz que a campainha
#               não está disponível naquele papel, em vez de citar um caminho que só resolve no core)
#   guard-debt  decisões seladas com `x_destination: mechanism` cuja guarda ainda NÃO foi feita: a dívida de decisão que
#               devia virar guarda (ADR onion-adr-decision-destination-2026-11). Feita = o nó tem `x_guard_done`, ou o
#               `x_guard` é um nó Q_ do corpus rastreado já fechado (done ou confirmed). O card de fora o medidor não lê:
#               a guarda de card feita se marca com `x_guard_done: AAAA-MM-DD` no nó. Selo sem o campo (todo selo
#               anterior ao campo) NÃO entra: é catraca, só o selo novo declara o destino. Mechanism com o Q_
#               inexistente no corpus vira linha E aviso (o ponteiro quebrou)
#   ask         reservas de PERGUNTA AO MAESTRO desta máquina (.claude/utils/orchestration/maestro-ask.sh): chave, dona, prazo,
#               viva ou vencida. A linha seal cujo nó já tem dona em outra sessão passa a `outro-dono`
#
# ── PARADO (a batuta, 2026-11-10) ─────────────────────────────────────────────────────────────
# O maestro: «tem gente parado e tarefa pela metade». O mercado julga ociosidade por PRAZO desde a última prova
# de progresso (heartbeat timeout do Temporal, visibility timeout do SQS, task heartbeat do Airflow), nunca pela
# frase de quem trabalha. Aqui a prova é o que o git e o forge registram: thread e merge levam a IDADE da última
# atividade (commit ou arquivo tocado na worktree; updatedAt do PR) e, a partir de --idle-hours (default 4),
# o estado diz PARADO. É medida de idade, não de intenção: quem espera o maestro também envelhece. Teto declarado: só
# conta o que o git VÊ — agente vivo que escreve só em arquivo ignorado ou fora da worktree sai PARADO falso, e o
# updatedAt do PR sobe também com bot e CI (PR parado pode sair em voo).
#
# ── QUEM EXECUTA (coluna actor, pedido do maestro em 2026-10-19) ─────────────────────────────
# Cada linha diz QUEM faz o ato seguinte e o comando pronto (coluna action). A classe só é dada onde a
# medição a PROVA; o resto é pista declarada:
#   faço-eu        a sessão executa (selo, checkpoint, merge pelo caminho verificado, prune, triagem);
#                  a pergunta oferece "Eu faço agora"
#   maestro-com-!  só roda com o prefixo `!` no prompt do maestro: o veto (exit 2) barra a sessão e o
#                  `!` não passa por ele (merge de PR de outro repo)
#   maestro-fora   precisa do que a sessão não tem: TTY, navegador, segredo, corpo (o `gh auth login`)
#   outro-dono     a worktree de OUTRA sessão ou agente (I3): não se toca, confere-se o dono
# A coluna hint, só nas linhas seal, copia LITERALMENTE o trecho do nó com forma de ato manual (sudo,
# `!`, "fora da sessão", "só o maestro", login, MOAT): pista para a sessão ler o nó, nunca classe.
#
# ── DESCOBERTA POR REFERÊNCIA (cláusula 1 da forja) ─────────────────────────────────────────
# O corpus não é varrido por palavra-chave "parece decisão": o nó entra porque o texto CITA o id dele,
# porque o maestro passou o tema, ou porque o git diz que o bloco dele mudou. Medido na forja
# (2026-10-12, antes dos nós da própria forja): 159 decision e 300 question abertos em 117 grafos — despejar isso na sessão seria
# ruído; nenhum deles tem opções em campo estruturado (vivem em label/narrative).
#
# ── O QUE ESTE SCRIPT NÃO FAZ (fronteira declarada) ─────────────────────────────────────────
# Ele NÃO decide o que é do maestro: lista o que está em voo. O FILTRO (o que dá para medir e decidir
# sozinho não vira pergunta) é o passo 2 do comando, julgamento da sessão. E os "trechos que parecem
# opções" são CÓPIA LITERAL de label/narrative por padrão fixo — (a)/(b), "opção X", frase com `?` e
# " ou " — nunca opção composta; nó sem trecho legível diz isso.
#
# Uso:  bash .claude/validation/decide-census.sh [<repo>] [--markdown|--tsv] [--cite <arquivo|->]
#                                               [--theme "<termos>"] [--window <dias>] [--no-gh]
#                                               [--foreign-repo <dono/nome>]... [--idle-hours <h>] [--self <sessão>]
#       bash .claude/validation/decide-census.sh [<repo>] --triage [--max-age-days N] [--markdown|--tsv]
#         → repassa ao irmão decide-triage.sh (candidatos à triagem em lote, cláusula 10 da decide-doctrine)
#   --measure        só com --tsv: acrescenta a coluna `since` (updatedAt do PR) e fecha a saída com a linha
#                    `measure merge … <medidos>/<pedidos> MEASURED|PARTIAL|UNMEASURED`: quem lê o arquivo (scene_calls.py,
#                    KG-vps-543) sabe se os PRs foram medidos sem ler a prosa dos avisos, e vê o arquivo cortado
#   --self <id>      o id de SESSÃO desta sessão (default: CLAUDE_CODE_SESSION_ID): a reserva dela vira faço-eu
# Env (bancada e sandbox; NUNCA para fingir medição — todo override ativo é declarado na saída, menos o DECIDE_GH_BUDGET_S,
# que é configuração do pulso e se acusa pelo estouro):
#   DECIDE_TODAY=<AAAA-MM-DD>   data de referência da janela (default: date +%F)
#   DECIDE_GH=<binário>         o `gh` a usar (default: gh)
#   DECIDE_GH_BUDGET_S=<seg>    teto do TEMPO SOMADO das chamadas ao gh (default: sem teto, só os 45 s de cada uma). Estourou,
#                               o que faltava sai «NÃO medido» e a linha measure sai UNMEASURED; grafos e worktrees seguem
#   DECIDE_NOW=<epoch>          relógio da IDADE (parado), default: agora
#   DECIDE_WT_JOBS=<n>          workers da pré-busca git por worktree (default 4; SAC-855)
#   ONION_ASK_DIR=<dir>         registro de perguntas ao maestro (default: o do .claude/utils/orchestration/maestro-ask.sh)
#   DECIDE_CENSUS_TOP=<n>       teto de linhas da projeção markdown (default 40); o RESTO é NOMEADO,
#                               nunca cortado em silêncio. O --tsv não corta.
# Exit: 0 = medido (inclusive "nada em voo", e com avisos nomeados) · 2 = entrada quebrada (sem índice
#       git, PyYAML ausente, grafo rastreado que não parseia, --cite ilegível, opção inválida).
# Determinístico, sem LLM, 0 tokens. Exercitado por lint-selftest.sh (run_decide_selftests).
# ===========================================================================
set -uo pipefail
# MODO TRIAGEM (D_FORGE_DECIDE_BATCH_TRIAGE_MODE_1111): `--triage [--max-age-days N]` repassa TODOS os argumentos ao
# medidor irmão, decide-triage.sh, achado AO LADO deste (por referência, nunca nome construído do candidato)
for _a in "$@"; do
  if [ "${_a}" = "--triage" ]; then
    _t="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/decide-triage.sh"
    [ -f "${_t}" ] || { echo "decide-census: --triage pede o medidor irmão ${_t}, ausente neste papel" >&2; exit 2; }
    exec bash "${_t}" "$@"
  fi
done
REPO=""; FMT="--markdown"; CITE=""; THEME=""; WINDOW="7"; NOGH="0"; FOREIGN=""; IDLE="4"; SELF=""; MEASURE="0"
_need() { [ $# -ge 2 ] && [ -n "$2" ] || { echo "decide-census: $1 exige um valor" >&2; exit 2; }; }   # rc 2, nunca o 1 do ${:?}
while [ $# -gt 0 ]; do
  case "$1" in
    --markdown|--tsv) FMT="$1" ;;
    --cite) _need "$@"; shift; CITE="$1" ;;
    --theme) _need "$@"; shift; THEME="$1" ;;
    --window) _need "$@"; shift; WINDOW="$1" ;;
    --no-gh) NOGH="1" ;;
    --measure) MEASURE="1" ;;
    --idle-hours) _need "$@"; shift; IDLE="$1" ;;
    --self) _need "$@"; shift; SELF="$1" ;;
    --foreign-repo) _need "$@"; shift
      # dono/nome, sem `-` inicial (viraria flag dentro do card), sem `..`; repetido entra uma vez
      LC_ALL=C grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9._-]+$' <<< "$1" && ! LC_ALL=C grep -q '\.\.' <<< "$1" \
        || { echo "decide-census: --foreign-repo exige dono/nome (${1})" >&2; exit 2; }
      case " ${FOREIGN,,} " in *" ${1,,} "*) ;;   # o GitHub não distingue maiúscula em dono/nome
        *) FOREIGN="${FOREIGN}${FOREIGN:+ }$1" ;; esac ;;
    --*) echo "decide-census: opção desconhecida: $1" >&2; exit 2 ;;
    *) REPO="$1" ;;
  esac
  shift
done
[ "${MEASURE}" = 0 ] || [ "${FMT}" = "--tsv" ] || { echo "decide-census: --measure só vale com --tsv" >&2; exit 2; }
case "${IDLE}" in ''|*[!0-9]*|0) echo "decide-census: --idle-hours inválido (${IDLE}) — inteiro >= 1" >&2; exit 2 ;; esac
case "${DECIDE_NOW:-0}" in *[!0-9]*) echo "decide-census: DECIDE_NOW inválido (${DECIDE_NOW}) — epoch em segundos" >&2; exit 2 ;; esac
case "${WINDOW}" in ''|*[!0-9]*) echo "decide-census: --window inválido (${WINDOW}) — inteiro >= 0 (0 desliga a janela)" >&2; exit 2 ;; esac
[[ "${DECIDE_GH_BUDGET_S:-1}" =~ ^[1-9][0-9]{0,4}$ ]] || { echo "decide-census: DECIDE_GH_BUDGET_S inválido (${DECIDE_GH_BUDGET_S}) — inteiro >= 1" >&2; exit 2; }
TOP="${DECIDE_CENSUS_TOP:-40}"
case "${TOP}" in ''|*[!0-9]*|0) echo "decide-census: DECIDE_CENSUS_TOP inválido (${TOP}) — inteiro >= 1. Recuso." >&2; exit 2 ;; esac
REPO="${REPO:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
[ -d "${REPO}" ] || { echo "decide-census: alvo inexistente: ${REPO}" >&2; exit 2; }
git -C "${REPO}" rev-parse --git-dir >/dev/null 2>&1 \
  || { echo "decide-census: sem índice git em ${REPO} — os grafos rastreados são a fonte; recuso medir outro conjunto" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "decide-census: python3 ausente — não meço sem ele (nunca 0 em silêncio)" >&2; exit 2; }

TMPD="$(mktemp -d)"; trap 'rm -rf "${TMPD}"' EXIT
if [ "${CITE}" = "-" ]; then
  cat > "${TMPD}/cite.txt"; CITE="${TMPD}/cite.txt"; CITE_LABEL="stdin"
elif [ -n "${CITE}" ]; then
  [ -r "${CITE}" ] || { echo "decide-census: --cite ilegível: ${CITE}" >&2; exit 2; }
  CITE_LABEL="${CITE}"
else CITE_LABEL=""; fi

# O DECIDE_GH_BUDGET_S fica FORA da lista: é o teto que o pulso passa em toda batida, não troca o que se mede, e o estouro
# dele já sai dito (NÃO medidos + UNMEASURED). Na lista, toda batida saía com «esta NÃO é a medição de produção».
# Override ativo é DECLARADO (lição do cc-delta-census, 2026-10-08: a causa herdada parecia a fonte).
OVR="$(env | LC_ALL=C grep -oE '^(DECIDE_(TODAY|GH|CENSUS_TOP|NOW)|ONION_ASK_DIR)=.*' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
TODAY="${DECIDE_TODAY:-$(date +%F)}"
GH="${DECIDE_GH:-gh}"

PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${REPO}" "${FMT}" "${CITE}" "${CITE_LABEL}" "${THEME}" "${WINDOW}" \
  "${NOGH}" "${TODAY}" "${TOP}" "${GH}" "${OVR}" "${FOREIGN}" "${IDLE}" "${SELF}" "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" "${MEASURE}" <<'PY'
import sys, os, re, json, subprocess, datetime, time
repo, fmt, cite, cite_label, theme, window, nogh, today, top, gh, ovr, foreign, idle_h, self_who, dc_dir, measure = sys.argv[1:17]
measure = measure == '1'
# «EU» é a SESSÃO (o id que o .claude/utils/orchestration/maestro-ask.sh grava), não o nome: --self <id> ou, por padrão, o
# CLAUDE_CODE_SESSION_ID do Claude Code. Sem nenhum, nenhuma reserva é "minha" (todas saem outro-dono, com o nome)
self_who = self_who or os.environ.get('CLAUDE_CODE_SESSION_ID', '')
window, top, idle_h = int(window), int(top), int(idle_h)
now_s = int(os.environ.get('DECIDE_NOW') or time.time())
def age_txt(ts):
    """idade desde o epoch ts → ('3h', parado?); ts None → ('idade não medida', False)"""
    if ts is None: return 'idade não medida', False
    h = max(0, now_s - int(ts)) / 3600
    return (f'{h:.0f}h' if h >= 1 else f'{h * 60:.0f}min'), h >= idle_h
try:
    import yaml
except ImportError:
    print('decide-census: PyYAML ausente — os grafos não podem ser lidos (fail-loud, nunca "nada em voo")', file=sys.stderr); sys.exit(2)
try:
    today_d = datetime.date.fromisoformat(today)
except ValueError:
    print(f'decide-census: DECIDE_TODAY inválido ({today}) — AAAA-MM-DD', file=sys.stderr); sys.exit(2)

def git(*a, cwd=None):
    r = subprocess.run(['git', '-C', cwd or repo, *a], capture_output=True, text=True)
    return r.returncode, r.stdout
def one(s): return ' '.join(str(s).split())
def clip(s, n):
    s = one(s); return s if len(s) <= n else s[:n - 1] + '…'

avisos = []
if ovr: avisos.append(f'override ativo, esta NÃO é a medição de produção: {ovr}')

# ── grafos rastreados, fora de fixture e vendor ─────────────────────────────────────────────
rc, out = git('-c', 'core.quotePath=false', 'ls-files', '-z', '--', '*.kg.yaml')
graphs = []
for g in out.split('\0'):
    if not g: continue
    parts = g.split('/')
    if 'fixtures' in parts or 'vendor' in parts: continue
    graphs.append(g)
graphs.sort()

open_nodes = []          # dicts
checkpoints = []
STATUS = {'open', 'confirmed', 'drifted', 'unverifiable', 'refuted', 'superseded', 'done'}
all_ids = {}             # id → (grafo, node_type, status) de TODO nó rastreado: para nomear o citado que não está na fila
mech_nodes = []          # decisões com x_destination: mechanism (o destino declarado): a dívida de guarda sai delas
for g in graphs:
    p = os.path.join(repo, g)
    if not os.path.isfile(p):
        avisos.append(f'grafo rastreado AUSENTE do disco (não medido): {g}'); continue
    try:
        txt = open(p, encoding='utf-8').read()
        # CSafeLoader (libyaml) quando existe: mesmo construtor seguro, parser em C. Medido em 2026-12-05 (SAC-827):
        # o parser puro levava ~40 s dos 57 s do census com carga ~9; com o C, o census inteiro caiu de 19 s para 7,6 s.
        d = yaml.load(txt, Loader=getattr(yaml, 'CSafeLoader', yaml.SafeLoader))
    except Exception as e:
        print(f'decide-census: grafo rastreado que NÃO PARSEIA (YAML ou UTF-8): {g}: {one(e)[:200]} — recuso medir o resto como se ele não existisse', file=sys.stderr)
        sys.exit(2)
    if not isinstance(d, dict):
        avisos.append(f'grafo rastreado sem mapa no topo (vazio ou não-dict), NÃO medido: {g}'); continue
    if not isinstance(d.get('nodes') or [], list):
        avisos.append(f'grafo com `nodes:` que não é lista, NÃO medido: {g}'); continue
    meta = d.get('meta') or {}
    if isinstance(meta, dict):
        ck = meta.get('x_drive_checkpoint', meta.get('drive_checkpoint'))
        if str(ck) == 'pending':
            ln = next((i + 1 for i, l in enumerate(txt.split('\n')) if re.match(r'^\s+(x_)?drive_checkpoint\s*:', l)), 0)
            note = meta.get('x_drive_checkpoint_note', meta.get('drive_checkpoint_note')) or '(sem nota)'
            checkpoints.append({'kind': 'checkpoint', 'ref': g, 'origin': f'{g}:{ln}', 'label': clip(note, 220),
                                'state': 'pending', 'via': 'meta', 'options': '', 'actor': 'faço-eu',
                                'action': f'depois do "selar": `bash .claude/validation/kg-drive-project.sh {g} --seal`'})
    # quem CHEGA por aresta a cada nó: as opções às vezes vivem como NÓS vizinhos (C_OPCAO_* → D_ por SUPPORTS),
    # não como trecho da prosa — medido na forja: 4 das 159 decisões abertas, e o padrão fixo sobre a prosa não as
    # via (o dogfood selou uma cópia de D_UNIDADE_BILHETAVEL_DO_ONION enxergando 4 das 6 opções).
    ntype_of = {str(n.get('id')): n.get('node_type') for n in (d.get('nodes') or []) if isinstance(n, dict)}
    # status por id DESTE grafo: o x_guard Q_ se procura primeiro aqui (o selador garante o Q_ no mesmo grafo), e só
    # depois no corpus; id repetido entre grafos esconderia dívida (achado da revisão: 3 Q_ repetidos no corpus real)
    local_status = {}
    for _n in d.get('nodes') or []:
        if isinstance(_n, dict): local_status.setdefault(str(_n.get('id')), _n.get('status'))
    incoming = {}
    for e in d.get('edges') or []:
        if isinstance(e, dict) and e.get('to') is not None and e.get('from') is not None:
            incoming.setdefault(str(e['to']), []).append(f"{e['from']} ({ntype_of.get(str(e['from']), '?')}, {e.get('edge_type')})")
    lines = txt.split('\n')
    idline = {}
    for i, l in enumerate(lines):
        m = re.match(r'^(\s*)-\s+id:\s*["\']?([A-Za-z0-9_]+)["\']?\s*(#.*)?$', l)
        if m: idline.setdefault(m.group(2), (i + 1, len(m.group(1))))
    # fim de bloco de cada nó: próximo `- id:` no mesmo recuo, ou linha de recuo menor
    starts = sorted(idline.values())
    for n in d.get('nodes') or []:
        if not isinstance(n, dict): continue
        all_ids.setdefault(str(n.get('id')), (g, n.get('node_type'), n.get('status')))
        if n.get('x_destination') == 'mechanism' and n.get('status') in ('done', 'confirmed'):
            mech_nodes.append({'graph': g, 'id': str(n.get('id')), 'label': one(n.get('label') or ''), 'local': local_status,
                               'guard': one(n.get('x_guard') or ''), 'built': bool(n.get('x_guard_done')),
                               'line': idline.get(str(n.get('id')), (0, 0))[0], 'impact': n.get('impact') or 0})
        if n.get('node_type') in ('decision', 'question') and n.get('status') not in STATUS:
            avisos.append(f"decision/question com status fora do vocabulário (não medido como aberto): {n.get('id')} = {n.get('status')!r} em {g}")
        if n.get('node_type') not in ('decision', 'question') or n.get('status') != 'open': continue
        nid = str(n.get('id'))
        ln, ind = idline.get(nid, (0, 0))
        if not ln:   # 11: fora da forma de bloco (flow-style, id que não é a 1ª chave, id fora do alfabeto)
            avisos.append(f'nó aberto fora da forma `- id:` de bloco: {nid} em {g} — entra por cite/tema, mas a JANELA e a linha de origem NÃO são medidas')
        end = len(lines)
        if ln:
            for j in range(ln, len(lines)):
                l = lines[j]
                if not l.strip(): continue
                lind = len(l) - len(l.lstrip())
                if lind < ind or (lind == ind and l.lstrip().startswith('-')) or (lind <= ind and l.lstrip().startswith('#')):
                    end = j; break
        # linhas de SENTIDO do nó: a do id, a do label e a da narrative (com continuação). Migração em
        # massa (aspas em data, locality, external_edges) toca o bloco de TODO nó e não é fio em voo —
        # medido na forja: com o bloco inteiro, a janela de 7 d trazia 170+ nós do corpus.
        sense = set()
        if ln:
            sense.add(ln)
            fi = ind + 2; k = ln
            while k < end:
                l = lines[k]; lind = len(l) - len(l.lstrip())
                if lind == fi and re.match(r'^\s*(label|narrative)\s*:', l):
                    sense.add(k + 1); k += 1
                    while k < end and (not lines[k].strip() or len(lines[k]) - len(lines[k].lstrip()) > fi):
                        sense.add(k + 1); k += 1
                    continue
                k += 1
        open_nodes.append({'graph': g, 'id': nid, 'type': n.get('node_type'), 'impact': n.get('impact') or 0,
                           'label': one(n.get('label') or ''), 'narrative': one(n.get('narrative') or ''),
                           'line': ln, 'end': end, 'sense': sense, 'incoming': incoming.get(nid, [])})

# ── dívida de guarda: decisão mechanism sem a guarda feita (depois do laço: o Q_ pode morar em outro grafo) ────────
guard_rows = []
for m in mech_nodes:
    if m['built']: continue
    gd = m['guard']
    if gd.startswith('Q_'):
        tgt = (m['graph'], 'question', m['local'][gd]) if gd in m['local'] else all_ids.get(gd)
        if tgt and tgt[2] in ('done', 'confirmed'): continue
        if not tgt:
            avisos.append(f"decisão mechanism com x_guard inexistente no corpus rastreado: {m['id']} → {gd} em {m['graph']} (o ponteiro da guarda quebrou)")
        if tgt and tgt[2] in ('superseded', 'refuted'):
            avisos.append(f"decisão mechanism com a guarda descartada: {m['id']} → {gd} está {tgt[2]} (troque o ponteiro ou o destino)")
            act = f"a guarda {gd} foi descartada ({tgt[2]}): troco o x_guard de {m['id']} pela guarda que a substitui, ou o maestro revê o destino"
        elif tgt:
            act = f"construo a guarda do nó {gd} (/meta:forge-guard) e fecho o {gd}; a dívida some quando ele fechar"
        else:
            act = f"conserto o ponteiro: crio o nó {gd} ou troco o x_guard de {m['id']} pelo card da guarda"
        st = f"guarda a construir: {gd} ({tgt[2] if tgt else 'INEXISTENTE'})"
    elif gd:
        act = f"construo a guarda do card {gd} (/meta:forge-guard) e, feita, gravo `x_guard_done: AAAA-MM-DD` no nó {m['id']}"
        st = f"guarda a construir: card {gd}"
    else:
        avisos.append(f"decisão mechanism sem x_guard: {m['id']} em {m['graph']} (selo escrito à mão? o selador exige o ponteiro)")
        act = f"aponto a guarda: gravo `x_guard: <CARD-123|Q_ID>` no nó {m['id']}"
        st = 'sem ponteiro de guarda'
    guard_rows.append({'kind': 'guard-debt', 'ref': m['id'], 'origin': f"{m['graph']}:{m['line']}", 'label': clip(m['label'], 220),
                       'state': st, 'via': 'x_destination', 'options': '', 'incoming': '', 'pri': 7, 'imp': m['impact'],
                       'actor': 'faço-eu', 'action': act})
# ── (a) citados por id ──────────────────────────────────────────────────────────────────────
cited = set()
if cite:
    try:
        ctoks = set(re.findall(r'[A-Za-z0-9_]+', open(cite, encoding='utf-8', errors='replace').read()))
    except Exception as e:
        print(f'decide-census: --cite ilegível: {e}', file=sys.stderr); sys.exit(2)
    clow = {t.casefold() for t in ctoks}
    cited = {n['id'] for n in open_nodes if n['id'].casefold() in clow}   # sem caixa: "d_x" também cita D_X
    # o citado que NÃO entrou é NOMEADO (achado do dogfood da forja: um id citado e inexistente sumia calado,
    # e a sessão leria a ausência como "não há o que decidir sobre ele")
    for t in sorted(t for t in ctoks if t not in cited and t.upper() not in {c.upper() for c in cited}):
        if not re.fullmatch(r'[A-Z][A-Z0-9]*_[A-Z0-9_]*[A-Z0-9]', t): continue
        if t in all_ids:
            gg, ty, stt = all_ids[t]
            if ty in ('decision', 'question') and stt == 'open': continue
            avisos.append(f'citado e fora da fila: {t} é {ty} {stt} em {gg} (não é decision/question open)')
        else:
            avisos.append(f'citado e INEXISTENTE no corpus rastreado: {t} (fixture e vendor ficam fora por desenho; erro de digitação?)')
# ── (b) tema: TODOS os termos, sem caixa ────────────────────────────────────────────────────
terms = [t.lower() for t in theme.split() if t]
def themed(n):
    hay = (n['id'] + ' ' + n['label'] + ' ' + n['narrative']).lower()
    return bool(terms) and all(t in hay for t in terms)
# ── (c) janela: bloco do nó tocado entre o último commit ANTES da janela e a árvore de trabalho ─
touched = set(); base_desc = 'desligada'
_rc_sh, _sh = git('rev-parse', '--is-shallow-repository')
if window > 0 and _sh.strip() == 'true':
    avisos.append('clone RASO (shallow): o histórico não chega à base da janela — janela NÃO medida (nada entra por window)')
    window = 0; base_desc = 'NÃO MEDIDA (clone raso)'
if window > 0:
    cutoff = today_d - datetime.timedelta(days=window)
    rc, base = git('rev-list', '-1', f'--before={cutoff.isoformat()}T00:00:00', 'HEAD')
    base = base.strip()
    if rc != 0:
        avisos.append('janela NÃO medida: o repo não tem HEAD legível'); base = ''
        base_desc = 'NÃO MEDIDA'
    else:
        if not base:
            base = '4b825dc642cb6eb9a060e54bf8d69288fbee4904'   # árvore vazia: todo commit está na janela
            base_desc = f'{window}d (repo mais novo que a janela: todo o histórico)'
        else:
            base_desc = f'{window}d (base {base[:10]})'
        rc, names = git('-c', 'core.quotePath=false', 'diff', '--name-only', base, '--', '*.kg.yaml')
        changed = {x for x in names.split('\n') if x} & set(graphs)
        bygraph = {}
        for n in open_nodes:
            if n['graph'] in changed: bygraph.setdefault(n['graph'], []).append(n)
        for g, ns in bygraph.items():
            rc, diff = git('diff', '-U0', base, '--', g)
            ranges = []
            for m in re.finditer(r'^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@', diff, re.M):
                s = int(m.group(1)); c = int(m.group(2)) if m.group(2) is not None else 1
                ranges.append((s, s + max(c, 1) - 1) if c else (s, s + 1))   # remoção pura toca a vizinhança
            for n in ns:
                if n['sense'] and any(a <= x <= b for a, b in ranges for x in n['sense']):
                    touched.add((g, n['id']))

# ── trechos de label/narrative que PARECEM opções: cópia literal, padrão fixo ───────────────
OPT_PATS = [
    re.compile(r'\((?:[a-hA-H]|[1-9]|i{1,3}|iv|v)\)\s*[^()]{3,160}?(?=\s*\((?:[a-hA-H]|[1-9]|i{1,3}|iv|v)\)|[.;]\s|$)'),
    re.compile(r'(?i)\bop[çc][ãa]o\s+[A-Z0-9]{1,3}\b[^.;]{0,160}'),
]
def options_of(n):
    text = n['label'] + ' ' + n['narrative']
    found = []
    for pat in OPT_PATS:
        for m in pat.finditer(text):
            s = clip(m.group(0), 160)
            if s not in found: found.append(s)
    if not found:
        for sent in re.split(r'(?<=[?.;!])\s+', text):
            if '?' in sent and re.search(r'\bou\b', sent): found.append(clip(sent, 160))
    return found   # sem teto: corte de trecho é corte silencioso (a 1ª versão parava em 4 e escondia (e) e (f))

# trechos com forma de ATO MANUAL: cópia literal com vizinhança, padrão fixo. Pista, nunca classe: o nó diz
# "do maestro (MOAT)" tanto quando o ato é um `!` quanto quando é uma decisão; a sessão lê o nó e decide o card.
MANUAL_PAT = re.compile(r'(?i)\bsudo\b|com `!`|`!` no prompt|fora da sess[ãa]o|gh auth login|pass insert|login interativo'
                        r'|\bTTY\b|do maestro \(MOAT\)|s[óo] o maestro|merge do maestro|maestro roda')
def manual_of(n):
    text = n['label'] + ' ' + n['narrative']
    found = []
    for m in MANUAL_PAT.finditer(text):
        a, b = max(0, m.start() - 60), min(len(text), m.end() + 60)
        s = ('…' if a else '') + one(text[a:b]) + ('…' if b < len(text) else '')
        if not any(m.group(0) in f for f in found): found.append(s)
    return found

seal_rows = []
for n in open_nodes:
    via = []
    if n['id'] in cited: via.append('cite')
    if themed(n): via.append('theme')
    if (n['graph'], n['id']) in touched: via.append('window')
    if not via: continue
    pri = 2 if 'cite' in via else (3 if 'theme' in via else 7)
    opts = options_of(n)
    seal_rows.append({'kind': 'seal', 'ref': n['id'], 'origin': f"{n['graph']}:{n['line']}", 'label': clip(n['label'], 220),
                      'state': f"{n['type']} impacto {n['impact']}", 'via': ','.join(via),
                      'options': ' ⟂ '.join(opts), 'pri': pri, 'imp': n['impact'],
                      'incoming': ' · '.join(n['incoming']), 'actor': 'faço-eu',
                      'action': f"depois da resposta: `bash .claude/validation/kg-decide-seal.sh {n['graph']} {n['id']} --chosen \"…\" --rejected \"…\" --date {today} --question \"…\" --destination <mechanism --guard <CARD-123|Q_ID> | design>`",
                      'hint': ' ⟂ '.join(manual_of(n))})

# ── PRs abertos (gh) — falha é AVISO NOMEADO ────────────────────────────────────────────────
# Falha por CREDENCIAL vira também uma linha `access` (maestro-fora): o conserto é um login interativo,
# que a sessão não tem como fazer (sem TTY nem navegador). Forma medida em 2026-10-19 com uma credencial
# inválida: "HTTP 401: Bad credentials … Try authenticating with:  gh auth login -h github.com".
AUTH_PAT = re.compile(r'(?i)gh auth login|HTTP 401|bad credentials|not logged in|authentication required')
VERIFIED = 'ops/pr-merge-verified.sh'   # (core-only): o caminho verificado de merge do core; o adotante não o tem
_rcv, _ls = git('ls-files', '--', VERIFIED)
has_verified = bool(_ls.strip()) and os.path.isfile(os.path.join(repo, VERIFIED))
access_rows = []
# o teto somado do gh (KG-vps-572): só o tempo gasto no gh conta, e quem chama recebe o que resta, até 45 s
import time
_gh_left = float(os.environ.get('DECIDE_GH_BUDGET_S') or 'inf'); gh_over = False
def gh_run(cmd):
    global _gh_left, gh_over
    if _gh_left <= 0: gh_over = True; raise subprocess.TimeoutExpired(cmd, 0)
    t0 = time.monotonic()
    try: return subprocess.run(cmd, cwd=repo, capture_output=True, text=True, timeout=min(45, _gh_left))
    except subprocess.TimeoutExpired:
        if _gh_left < 45: gh_over = True
        raise
    finally: _gh_left -= time.monotonic() - t0
def gh_prs(target):
    """→ (lista de PRs, motivo da falha). target '' = este repo; senão dono/nome."""
    cmd = [gh, 'pr', 'list', '--state', 'open', '--limit', '100', '--json', 'number,title,headRefName,isDraft,statusCheckRollup,updatedAt']
    if target: cmd += ['-R', target]
    try:
        r = gh_run(cmd)
        if r.returncode != 0:
            err = r.stderr or r.stdout
            if AUTH_PAT.search(err) and not access_rows:
                envtok = [k for k in ('GH_TOKEN', 'GITHUB_TOKEN') if os.environ.get(k)]
                fix = (f'a credencial vem de {"/".join(envtok)} no AMBIENTE, que vence o login guardado: troque ou remova a variável onde o Claude Code é lançado (`.env`, perfil do shell) e reabra a sessão · conferir: `gh auth status`'
                       if envtok else
                       'num terminal FORA da sessão (é interativo, com código no navegador): `gh auth login -h github.com` · conferir: `gh auth status`')
                access_rows.append({'kind': 'access', 'ref': 'gh-auth', 'origin': target or 'este repo',
                                    'label': f'o gh não autentica: {clip(err, 140)}', 'state': 'sem credencial', 'via': 'gh',
                                    'options': '', 'pri': 1, 'imp': 0, 'actor': 'maestro-fora',
                                    'action': fix + ' · depois a sessão re-mede (`/meta:decide`)'})
            return None, f'rc {r.returncode}: {clip(err, 160)}'
        prs = json.loads(r.stdout or 'null')
        if not isinstance(prs, list): return None, 'resposta não é lista JSON'
        return prs, ''
    except FileNotFoundError: return None, f'binário ausente ({gh})'
    except subprocess.TimeoutExpired: return None, 'teto somado do gh estourado' if gh_over else 'timeout de 45 s'
    except ValueError as e: return None, f'JSON ilegível: {clip(e, 120)}'
BAD = {'FAILURE', 'CANCELLED', 'TIMED_OUT', 'ACTION_REQUIRED', 'STARTUP_FAILURE', 'ERROR'}
def pr_age(p):
    """updatedAt do PR → (texto, parado?); o gh sem o campo (versão velha, stub) diz que não mediu"""
    u = p.get('updatedAt')
    if not u: return age_txt(None)
    try: return age_txt(datetime.datetime.fromisoformat(str(u).replace('Z', '+00:00')).timestamp())
    except ValueError: return age_txt(None)
def checks_of(p):
    ok = fail = pend = 0; fails = []
    for c in p.get('statusCheckRollup') or []:
        concl = (c.get('conclusion') or '').upper(); st = (c.get('status') or '').upper(); state = (c.get('state') or '').upper()
        if concl in BAD or state in BAD: fail += 1; fails.append(c.get('name') or c.get('context') or '?')
        elif (st and st != 'COMPLETED') or state in ('PENDING', 'EXPECTED'): pend += 1
        else: ok += 1
    st = f'checks {ok} ok · {fail} falha · {pend} em curso' + (f' (falha: {", ".join(fails[:3])}{"…" if len(fails) > 3 else ""})' if fails else '')
    if p.get('isDraft'): st = 'rascunho · ' + st
    return ok, fail, pend, st
_mm = {}
def merge_method(target):
    """o que o repo ACEITA (gh repo view; target '' = este) → {'--rebase','--squash','--merge'}; ilegível → None."""
    if target in _mm: return _mm[target]
    try:
        r = gh_run([gh, 'repo', 'view', *([target] if target else []), '--json', 'squashMergeAllowed,rebaseMergeAllowed,mergeCommitAllowed'])
        d = json.loads(r.stdout or 'null') if r.returncode == 0 else None
    except (FileNotFoundError, subprocess.TimeoutExpired, ValueError): d = None
    _mm[target] = None if not isinstance(d, dict) else {f for k, f in (('rebaseMergeAllowed', '--rebase'), ('squashMergeAllowed', '--squash'), ('mergeCommitAllowed', '--merge')) if d.get(k) is True}
    return _mm[target]
# O PR de UPDATE de adotante (/meta:adopt --update: chore/onion-update-<pin>, ou a adoção onion/adopt) traz um
# merge real com onion/vendor; rebase e squash o linearizam e o update seguinte conflita em falso (medido em
# 2026-10-08 num adotante). Ele é merge commit. Os outros seguem a ordem da casa (rebase, squash, merge), e o
# card DIZ que o método foi inferido: o medidor não conhece a convenção do repo alheio.
UPDATE_HEAD = re.compile(r'^(chore/onion-update-|onion/(adopt|vendor)$)')
def merge_flag(target, head):
    allowed = merge_method(target)
    if UPDATE_HEAD.match(head or ''):
        if allowed is None or '--merge' in allowed: return '--merge', ' (PR de update do Onion: merge commit, para a onion/vendor seguir ancestral da main)'
        return '', ' (PR de update do Onion e o repo NÃO aceita merge commit: rebase ou squash quebram o próximo update — resolva no forge antes)'
    if allowed is None: return '--rebase', ' (método NÃO medido: confira com `gh repo view' + (f' {target}' if target else '') + ' --json squashMergeAllowed,rebaseMergeAllowed,mergeCommitAllowed`)'
    for f in ('--rebase', '--squash', '--merge'):
        if f in allowed: return f, (f' (inferido: o 1º que o repo aceita na ordem rebase, squash, merge; aceita {len(allowed)})' if len(allowed) > 1 else '')
    return '', ' (o repo não aceita nenhum método pela API: confira no forge)'

merge_rows = []; pr_desc = ''; pr_repos = []   # um por repo pedido: True se os PRs dele foram medidos por inteiro
if nogh == '1':
    avisos.append('PRs NÃO medidos (--no-gh): "nenhum PR" aqui não quer dizer zero PRs'); pr_desc = 'NÃO MEDIDOS (--no-gh)'
    if foreign.split(): avisos.append(f'--foreign-repo ignorado por --no-gh: {foreign}')
else:
    prs, why = gh_prs('')
    pr_repos.append(not why and len(prs) < 100)
    if why:
        avisos.append(f'gh indisponível — PRs abertos e CI NÃO medidos ({why}); a ausência de linhas merge NÃO é zero PRs')
        pr_desc = 'NÃO MEDIDOS'
    else:
        pr_desc = f'{len(prs)} aberto(s)'
        if len(prs) >= 100: avisos.append('100 PRs abertos: o limite do gh foi atingido, pode haver mais')
        for p in prs:
            n = p.get('number'); ok, fail, pend, st = checks_of(p)
            if fail: act = f'investigo e conserto o check vermelho: `gh pr checks {n}`'
            elif pend: act = f'acompanho o CI em segundo plano (o `--watch` passa do teto de uma chamada): `gh pr checks {n} --watch`'
            elif not ok: act = f'sem check nenhum no head: confiro se o CI disparou (`gh pr view {n} --json headRefOid,statusCheckRollup`) antes de qualquer merge'
            elif p.get('isDraft'): act = f'depois do "sim": `gh pr ready {n}` e espero o CI'
            elif has_verified: act = f'depois do "sim", pelo caminho verificado: `bash {VERIFIED} {n} --sync`'   # (core-only)
            else:
                mf, why = merge_flag('', p.get('headRefName'))
                act = (f'depois do "sim": `gh pr checks {n}` (todos verdes) e `gh pr merge {n} {mf}`{why} — este repo não tem caminho verificado de merge'
                       if mf else f'não mergeio: {why.strip(" ()")}')
            at, stopped = pr_age(p)
            st = ('PARADO · ' if stopped else '') + st + f' · sem movimento há {at}'
            merge_rows.append({'kind': 'merge', 'ref': f"PR#{n}", 'origin': p.get('headRefName') or '',
                               'label': clip(p.get('title') or '', 200), 'state': st, 'via': 'gh', 'options': '', 'since': p.get('updatedAt') or '',
                               'pri': 1 if fail else 4, 'imp': 0, 'actor': 'faço-eu', 'action': act})
    # PRs de OUTRO repo (o maestro ou a conversa os nomeia): a sessão lê, mas não mergeia — a trava veta
    # `gh pr merge` em qualquer forma, inclusive com `-R`; o escape declarado é o `!` no prompt do maestro.
    for fr in [x for x in foreign.split() if x]:
        fprs, fwhy = gh_prs(fr)
        pr_repos.append(not fwhy and len(fprs) < 100)
        if fwhy:
            avisos.append(f'repo alheio {fr}: PRs NÃO medidos ({fwhy})'); continue
        if not fprs:
            avisos.append(f'repo alheio {fr}: 0 PRs abertos (medido)'); continue
        if len(fprs) >= 100: avisos.append(f'repo alheio {fr}: PRs NÃO medidos (por inteiro: o limite de 100 do gh foi atingido)')
        for p in fprs:
            n = p.get('number'); ok, fail, pend, st = checks_of(p)
            if fail or pend:
                act = f'leio o CI e trago o diagnóstico: `gh pr checks {n} -R {fr}` (o conserto é na branch do PR, não aqui)'
                actor = 'faço-eu'
            elif p.get('isDraft'):
                act = (f'é RASCUNHO (o gh recusa o merge): quem o abriu marca pronto, no SEU prompt `! gh pr ready {n} -R {fr}`,'
                       ' e o CI de lá roda · depois a sessão re-mede e traz o card do merge')
                actor = 'maestro-com-!'
            else:
                mflag, why = merge_flag(fr, p.get('headRefName'))
                act = ((f'no SEU prompt, com o prefixo: `! gh pr merge {n} -R {fr} {mflag} --delete-branch`{why}' if mflag
                        else f'não há comando seguro: {why.strip(" ()")}')
                       + ('' if ok else ' (sem check nenhum no head: nada conferiu este PR)')
                       + f' · conferir: `gh pr view {n} -R {fr} --json state -q .state` = MERGED · depois a sessão segue o que dependia dele')
                actor = 'maestro-com-!'
            merge_rows.append({'kind': 'merge', 'ref': f"{fr}#{n}", 'origin': p.get('headRefName') or '',
                               'label': clip(p.get('title') or '', 200), 'state': st, 'via': 'gh -R', 'options': '', 'since': p.get('updatedAt') or '',
                               'pri': 1 if fail else 4, 'imp': 0, 'actor': actor, 'action': act})

# ── worktrees com trabalho não empurrado ────────────────────────────────────────────────────
thread_rows = []; other_branches = {}
rc, wl = git('worktree', 'list', '--porcelain')
rc_r, remotes = git('remote')
has_remote = bool(remotes.strip())
if not has_remote: avisos.append('repo sem remoto: "não empurrado" não é medível (conto só o não commitado)')
# PRÉ-BUSCA COM PARALELISMO LIMITADO (SAC-855): as três medidas git por worktree, em série, custavam 36 s de 38 s
# (253 chamadas, 06/12). DECIDE_WT_JOBS workers (padrão 4: a máquina é compartilhada); o laço abaixo segue na mesma
# ordem e lê o resultado daqui, com as mesmas regras de antes.
import concurrent.futures
try: _wt_jobs = max(1, int(os.environ.get('DECIDE_WT_JOBS') or 4))
except ValueError: _wt_jobs = 4
def _wt_measure(path):
    rc1, st = git('status', '--porcelain', cwd=path)
    dirty = len([x for x in st.split('\n') if x.strip()]) if rc1 == 0 else -1
    unp = 0
    if has_remote:
        rc2, cnt = git('rev-list', '--count', 'HEAD', '--not', '--remotes', cwd=path)
        unp = int(cnt.strip()) if rc2 == 0 and cnt.strip().isdigit() else -1
    if dirty == 0 and unp == 0: return rc1, st, dirty, unp, 1, ''
    rc3, ct = git('log', '-1', '--format=%at', cwd=path)
    return rc1, st, dirty, unp, rc3, ct
_wt_paths = []
for blk in wl.strip().split('\n\n') if wl.strip() else []:
    _kv = dict(l.partition(' ')[::2] for l in blk.split('\n'))   # a mesma leitura do laço abaixo
    _pp = _kv.get('worktree', '')
    if 'prunable' not in _kv and os.path.isdir(_pp): _wt_paths.append(_pp)
with concurrent.futures.ThreadPoolExecutor(max_workers=_wt_jobs) as _ex:
    WT_MEASURE = dict(zip(_wt_paths, _ex.map(_wt_measure, _wt_paths)))
for blk in wl.strip().split('\n\n') if wl.strip() else []:
    kv = {}
    for l in blk.split('\n'):
        k, _, v = l.partition(' '); kv[k] = v
    path = kv.get('worktree', ''); br = kv.get('branch', '').replace('refs/heads/', '') or ('(detached)' if 'detached' in kv else '?')
    ra = os.path.abspath(repo)
    rel = os.path.relpath(path, ra) if (path == ra or path.startswith(ra + os.sep)) else path
    if 'prunable' in kv or not os.path.isdir(path):
        thread_rows.append({'kind': 'thread', 'ref': br, 'origin': rel, 'label': 'worktree prunable (o diretório sumiu)',
                            'state': 'prunable', 'via': 'git', 'options': '', 'pri': 5, 'imp': 0,
                            'actor': 'faço-eu', 'action': 'limpo o registro: `git worktree prune`'}); continue
    if os.path.realpath(path) != os.path.realpath(ra) and br not in ('(detached)', '?'): other_branches[br] = path
    rc1, st, dirty, unp, rc3, ct = WT_MEASURE.get(path) or _wt_measure(path)
    if dirty == 0 and unp == 0: continue
    # IDADE da última atividade: o mais novo entre o commit do HEAD e os arquivos tocados (até 200, para não
    # varrer árvore enorme); nenhum dos dois legível → "idade não medida", nunca "parado"
    stamps = []
    # %at (data de AUTOR), não %ct: rebase e amend renovam a do committer e fariam trabalho velho parecer fresco (achado da
    # revisão independente de 2026-11-10). O mtime do índice NÃO entra: o próprio `git status` acima o reescreve.
    if rc3 == 0 and ct.strip().isdigit(): stamps.append(int(ct.strip()))
    if rc1 == 0:
        for x in [x for x in st.split('\n') if x.strip()][:200]:
            fp = os.path.join(path, x[3:].split(' -> ')[-1].strip('"'))
            try: stamps.append(int(os.lstat(fp).st_mtime))
            except OSError: pass
    at, stopped = age_txt(max(stamps) if stamps else None)
    tstate = f"{'PARADO' if stopped else 'em voo'} · última atividade há {at}"
    lab = f"{'?' if dirty < 0 else dirty} arquivo(s) não commitado(s) · {'?' if unp < 0 else unp} commit(s) não empurrado(s)"
    # DONO: só a worktree onde o medidor roda é provadamente desta sessão. A de agente (`.claude/worktrees/agent-*`)
    # é do agente enquanto ele roda (I3, medido em 2026-09-02: um amend colidiu com o commit dele), e qualquer
    # outra pode ser de outra sessão — o medidor não sabe, e por isso não oferece mexer nela.
    if os.path.realpath(path) == os.path.realpath(ra):
        actor = 'faço-eu'
        act = (f'commito o pendente e empurro: `git -C {rel} push -u origin {br}`' if br not in ('main', 'master', '(detached)', '?')
               else f'está em {br}: crio uma branch de tópico, commito e empurro (commit na main é barrado)')
    else:
        actor = 'outro-dono'
        act = (f"é de outra sessão ou agente (I3): não toco. Confiro o dono: `git -C {path} log -1 --format='%h %cr %s'`"
               ' · abandonada? quem a abriu empurra ou remove')
    thread_rows.append({'kind': 'thread', 'ref': br, 'origin': rel, 'label': lab, 'state': tstate, 'via': 'git',
                        'options': '', 'pri': 5, 'imp': 0, 'actor': actor, 'action': act})

# ── inbox/inbound/kg-inbox de 1º nível ──────────────────────────────────────────────────────
triage_rows = []
for sub in ('docs/evolution/inbox', 'docs/evolution/inbound', 'docs/evolution/kg-inbox'):
    p = os.path.join(repo, sub)
    if not os.path.isdir(p): continue
    items = sorted(x for x in os.listdir(p) if not x.startswith(('_', '.')) and x != 'README.md')
    if items:
        cmdt = '/meta:kg-inbox' if sub.endswith('kg-inbox') else '/meta:co-evolve'
        triage_rows.append({'kind': 'triage', 'ref': sub, 'origin': sub, 'label': f'{len(items)} item(ns) não processado(s): ' + clip(', '.join(items), 180),
                            'state': f'{len(items)}', 'via': 'fs', 'options': '', 'pri': 6, 'imp': 0,
                            'actor': 'faço-eu', 'action': f'trio pelo comando da casa: `{cmdt}`'})

# ── sinais da campainha sem ack (o leitor da casa; o estado mora fora do repo) ──────────────────
signal_rows = []; bell_desc = 'não disponível neste papel (o leitor da campainha não viaja com esta cópia do censo)'
# o leitor se acha AO LADO deste medidor (../utils/co-evolution/), nunca por caminho do core: o bundle do plugin leva o
# censo sem o co-evolution, e lá a REGRA 74 (Caminho .claude/ NU dentro de plugin só resolve no core, com catraca)
# barrou a 1ª forma (CI do PR #1577, 2026-11-10)
_bell = os.path.join(os.path.dirname(dc_dir), 'utils', 'co-evolution', 'doorbell-state.py')
if os.path.isfile(_bell):
    try:
        # o estado é indexado pela raiz em que a SESSÃO roda (a principal); numa worktree, a raiz dela daria "absent"
        _bc, _bg = git('rev-parse', '--path-format=absolute', '--git-common-dir')
        _broot = os.path.dirname(_bg.strip()) if _bc == 0 and _bg.strip().endswith('/.git') else os.path.abspath(repo)
        r = subprocess.run([sys.executable, '-I', _bell, '--repo', _broot, '--list'], capture_output=True, text=True, timeout=20)
        blines = (r.stdout or '').strip().split('\n')
    except (OSError, subprocess.TimeoutExpired): blines = ['state=unreadable']
    m = re.match(r'state=(\w+) expired=(\d+) held=(\d+) unacked=(\d+)', blines[0] if blines else '')
    if not m:
        avisos.append('campainha: o leitor não respondeu na forma esperada — sinais sem ack NÃO medidos'); bell_desc = 'NÃO MEDIDA'
    else:
        bstate, nexp, nheld, nun = m.group(1), int(m.group(2)), int(m.group(3)), int(m.group(4))
        bell_desc = f'{bstate}, {nun} sem ack'
        if bstate == 'unreadable': avisos.append('campainha: estado ILEGÍVEL — sinais sem ack NÃO medidos')
        if nun:
            listed = [l.split('\t') for l in blines[1:] if l.count('\t') == 2]
            signal_rows.append({'kind': 'signal', 'ref': 'campainha', 'origin': 'doorbell',
                                'label': clip(f'{nun} sinal(is) sem ack ({nexp} vencido(s) de reaviso, {nheld} retido(s)): '
                                              + (', '.join(f'{x[2]} ({x[0]} {x[1]})' for x in listed) or 'ainda no reaviso'), 220),
                                'state': f'{nun} sem ack', 'via': 'doorbell', 'options': '', 'pri': 5 if not nexp else 3, 'imp': 0,
                                'actor': 'faço-eu', 'action': 'leio pela campainha (`read_signal`), trio e dou `ack_signal`; o arquivo sai da caixa por `/meta:co-evolve`'})

# ── perguntas ao maestro reservadas (.claude/utils/orchestration/maestro-ask.sh): chave, dona, prazo ─────────────
ask_rows = []; asks = {}; ask_desc = 'registro ausente'
_ask_tool = os.path.isfile(os.path.join(repo, '.claude/utils/orchestration/maestro-ask.sh'))   # porta antiga sem o utilitário: a linha seal não oferece o comando
_ask_dir = os.environ.get('ONION_ASK_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.join(os.path.expanduser('~'), '.local', 'state'), 'onion', 'maestro-asks')
_rcg, _gcd = git('rev-parse', '--path-format=absolute', '--git-common-dir')
repo_name = os.path.basename(os.path.dirname(_gcd.strip())) if _rcg == 0 and _gcd.strip() else os.path.basename(os.path.abspath(repo))
if os.path.isdir(_ask_dir):
    try:
        for fn in sorted(os.listdir(_ask_dir)):
            if not fn.endswith('.ask'): continue
            try: f5 = open(os.path.join(_ask_dir, fn), encoding='utf-8').read().partition('\n')[0].split('\t')   # a 2ª linha são as opções estruturadas
            except OSError: avisos.append(f'pergunta reservada ilegível: {fn}'); continue
            if len(f5) < 5 or not f5[3].isdigit() or not f5[4].isdigit():
                avisos.append(f'pergunta reservada fora da forma (chave, dona, sessão, desde, prazo): {fn}'); continue
            asks[f5[0]] = {'owner': f5[1], 'session': f5[2], 'since': int(f5[3]), 'deadline': int(f5[4]), 'q': f5[5] if len(f5) > 5 else ''}
        ask_desc = f'{len(asks)} reservada(s)'
    except OSError as e:
        avisos.append(f'registro de perguntas ao maestro ilegível ({clip(e, 80)}) — donas NÃO medidas'); ask_desc = 'NÃO MEDIDO'
def _iso(t): return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%MZ')
for k, a in sorted(asks.items()):
    live = a['deadline'] > now_s
    mine = bool(self_who) and a['session'] == self_who
    if live and mine: actor, act = 'faço-eu', f'é sua: pergunte ao maestro e, selado, feche com `bash .claude/utils/orchestration/maestro-ask.sh release {k} --owner {a["owner"]} --resolution "…"`'
    elif live: actor, act = 'outro-dono', ''
    else: actor, act = 'faço-eu', f'VENCIDA: confiro com {a["owner"]} se ainda está com ela; sem resposta, assumo com `bash .claude/utils/orchestration/maestro-ask.sh claim {k} --owner <sessão> --takeover`'
    ask_rows.append({'kind': 'ask', 'ref': k, 'origin': a['owner'],
                     'label': clip(f"pergunta ao maestro de {a['owner']} (sessão {a['session']}) desde {_iso(a['since'])}, prazo {_iso(a['deadline'])}" + (f": {a['q']}" if a['q'] else ''), 220),
                     'state': 'viva' if live else 'VENCIDA', 'via': 'ask', 'options': '', 'pri': 6 if live else 2, 'imp': 0,
                     'actor': actor, 'action': act})
# a linha seal diz a DONA da pergunta: com dona viva em outra sessão, não se pergunta de novo — leva-se o id
for r in seal_rows:
    a = asks.get(f"{repo_name}#{r['ref']}")
    if a and a['deadline'] > now_s and not (self_who and a['session'] == self_who):
        r['actor'] = 'outro-dono'; r['ask'] = f"reservada por {a['owner']} até {_iso(a['deadline'])}: não pergunte, leve o id a ela"
    elif a:
        r['ask'] = f"reservada por {a['owner']}" + (' (VENCIDA)' if a['deadline'] <= now_s else ' (sua)')
    elif _ask_tool:
        r['ask'] = f"SEM DONA: antes de perguntar, `bash .claude/utils/orchestration/maestro-ask.sh claim {repo_name}#{r['ref']} --owner <sessão>` (rc 3 = já tem dona)"

# o PR cuja branch está na worktree de OUTRA sessão é dela (I3): consertar ou mergear daqui colide com quem empurra
for r in merge_rows:
    if r['via'] == 'gh' and r['origin'] in other_branches:
        r['actor'] = 'outro-dono'
        r['action'] = f"a branch está na worktree {other_branches[r['origin']]}, de outra sessão ou agente (I3): não toco antes de ela fechar"
for r in checkpoints: r.update(pri=0, imp=0)
rows = checkpoints + access_rows + merge_rows + seal_rows + ask_rows + thread_rows + signal_rows + triage_rows + guard_rows
KORD = {'checkpoint': 0, 'access': 1, 'merge': 2, 'seal': 3, 'ask': 4, 'thread': 5, 'signal': 6, 'triage': 7, 'guard-debt': 8}
rows.sort(key=lambda r: (r['pri'], KORD.get(r['kind'], 9), -int(r['imp'] or 0), r['ref']))

def tsvc(s): return str(s).replace('\t', ' ').replace('\n', ' ')
if fmt == '--tsv':
    COLS = ('kind', 'ref', 'origin', 'label', 'state', 'via', 'options', 'incoming', 'actor', 'action', 'hint', 'ask') + (('since',) if measure else ())
    print('\t'.join(COLS))
    for r in rows: print('\t'.join(tsvc(r.get(k, '')) for k in COLS))
    for a in avisos: print(f'warn\t-\t-\t{tsvc(a)}' + '\t' * (len(COLS) - 4))
    if measure:
        done = 'UNMEASURED' if gh_over else 'MEASURED' if pr_repos and all(pr_repos) else 'PARTIAL' if any(pr_repos) else 'UNMEASURED'
        print(f'measure\tmerge\t-\t{sum(pr_repos)}/{len(pr_repos)}\t{done}' + '\t' * (len(COLS) - 5))
    sys.exit(0)

KH = {'checkpoint': 'checkpoint pendente — BLOQUEIA (P0.5 do /meta:drive: o lote anterior não foi selado)',
      'access': 'access — credencial que falta (o conserto é do maestro, fora da sessão)',
      'merge': 'merge — PRs abertos e o CI (deste repo: a sessão oferece o caminho verificado; de outro repo: o maestro, com o prefixo `! `)',
      'seal': 'seal — nós decision/question abertos (candidatos a selo; o FILTRO decide se são do maestro)',
      'thread': 'thread — worktrees com trabalho não commitado ou não empurrado',
      'triage': 'triage — inbox/inbound/kg-inbox com itens não processados',
      'ask': 'ask — perguntas ao maestro com dona (uma sessão por chave; a vencida se assume com --takeover; «eu» é o id da sessão, de --self ou do CLAUDE_CODE_SESSION_ID)',
      'signal': 'signal — sinais da campainha sem ack',
      'guard-debt': 'guard-debt — decisões com destino mecanismo e a guarda ainda não feita (a dívida de decisão sem guarda)'}
print(f'# decide-census · {today} · {len(rows)} linha(s) em voo')
print(f'fontes: grafos={len(graphs)} · nós decision/question open={len(open_nodes)} · janela={base_desc} · '
      f'cite={cite_label or "—"} · tema={(chr(34) + theme + chr(34)) if terms else "—"} · PRs={pr_desc} · '
      f'parado={idle_h}h · campainha={bell_desc} · perguntas={ask_desc} · '
      f'dívida de guarda={len(guard_rows)} de {len(mech_nodes)} decisão(ões) mechanism')
# quem executa, contado: a sessão lê isto antes de compor (o que é "faço-eu" vira oferta, o "maestro-*" vira card)
ACT = {'faço-eu': '🤖 faço-eu', 'maestro-com-!': '⌨️ maestro-com-!', 'maestro-fora': '🙋 maestro-fora', 'outro-dono': '↪️ outro-dono'}
cnt = {}; nseal = 0
for r in rows:
    if r['kind'] == 'seal': nseal += 1; continue   # a DECISÃO é do maestro; o selo depois dela é sempre da sessão
    cnt[r.get('actor', '?')] = cnt.get(r.get('actor', '?'), 0) + 1
print('quem executa: ' + ' · '.join(f'{ACT.get(k, k)} {cnt.get(k, 0)}' for k in ACT)
      + f' · 🗳️ decisões a selar {nseal}' + (f" · ⚠️ sem classe {cnt['?']}" if cnt.get('?') else ''))
if avisos:
    print('\n## ⚠️ Avisos (medição incompleta ou não-produção — leia antes das linhas)')
    for a in avisos: print(f'- {a}')
shown = rows[:top]; rest = rows[top:]
# o comando que se REPETE linha a linha sai uma vez, no cabeçalho da seção; a linha ▶ fica para o que é único
SH = {'seal': f"  ▶ 🗳️ a decisão é do maestro; o selo, depois da resposta, é {ACT['faço-eu']} — `bash .claude/validation/kg-decide-seal.sh <grafo> <ID> --chosen \"…\" --rejected \"…\" --date {today} --question \"…\" --destination <mechanism --guard <CARD-123|Q_ID> | design>`",
      'thread': f"  ▶ {ACT['outro-dono']} = de outra sessão ou agente (I3): não toco; confiro o dono com `git -C <caminho> log -1 --format='%h %cr %s'`, e quem a abriu empurra ou remove"}
def badge(r): return ACT.get(r.get('actor'), '⚠️ sem classe')
cur = None
for r in shown:
    if r['kind'] != cur:
        cur = r['kind']; print(f"\n## {KH[cur]}")
        if cur == 'seal' or (cur == 'thread' and any(x['kind'] == 'thread' and x.get('actor') == 'outro-dono' for x in shown)):
            print(SH[cur])
    if r['kind'] == 'seal':
        print(f"- 🗳️ [{r['via']}] `{r['ref']}` ({r['state']}) — {r['origin']} — {r['label']}")
        print(f"  - trechos com forma de opção (cópia literal; podem não ser as opções): {('«' + r['options'].replace(' ⟂ ', '» · «') + '»') if r['options'] else '(nenhum trecho com forma de opção no nó — compor com embasamento, ou a opção é pesquisar antes)'}")
        if r['incoming']:
            print(f"  - chegam por aresta (leia-os: opções e objeções às vezes vivem aqui): {r['incoming']}")
        if r.get('ask'):
            print(f"  - dona da pergunta: {r['ask']}")
        if r.get('hint'):
            print(f"  - pista de ATO MANUAL depois do selo (cópia literal; leia o nó, o card é seu): «{r['hint'].replace(' ⟂ ', '» · «')}»")
    elif r['kind'] == 'merge':
        print(f"- {badge(r)} {r['ref']} `{r['origin']}` — {r['label']} · {r['state']}")
    elif r['kind'] in ('thread', 'ask'):
        print(f"- {badge(r)} `{r['ref']}` — {r['origin']} — {r['label']} · {r['state']}")
    else:
        print(f"- {badge(r)} `{r['ref']}` — {r['origin']} — {r['label']}")
    if r['kind'] != 'seal' and r.get('actor') != 'outro-dono':
        print(f"  - ▶ {r.get('action') or '(sem comando medido)'}")
if rest:
    print(f'\n⚠️ TETO: mostradas {len(shown)} de {len(rows)} linhas (DECIDE_CENSUS_TOP={top}), na ordem bloqueio→atenção.')
    print(f'   As {len(rest)} restantes NÃO são zero — NOMEADAS: ' + ', '.join(f"{r['kind']}:{r['ref']}" for r in rest))
    print('   Conjunto completo: `bash .claude/validation/decide-census.sh . --tsv`.')
if rows: print(f'\nVEREDITO: {len(rows)} fio(s) em voo — FILTRAR o que é do maestro antes de perguntar.')
elif avisos: print('\nVEREDITO: NADA MEDIDO EM VOO — mas a medição está INCOMPLETA (ver avisos); não é "nada a decidir".')
else: print('\nVEREDITO: NADA EM VOO — nenhuma linha medida; se o maestro tem tema, passe --theme ou --cite.')
PY
