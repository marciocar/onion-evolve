#!/usr/bin/env bash
# ===========================================================================
# session-open.sh — o ABRIDOR ÚNICO das sessões longas do Claude Code nesta máquina (core-only).
#
# Uso:
#   bash ops/session-open.sh <nome> [--dry-run] [--no-attach] [--resume <id> | --new] [--dir <pasta>] [--mode <permission-mode>]
#   bash ops/session-open.sh --all  [--dry-run]   reabre, sem anexar, toda sessão dona do registro de posse
#   bash ops/session-open.sh --list               o que existe: sessão tmux, processo claude e pasta de cada sessão dona
#
# A PASTA (pedido do maestro, 2026-12-16): por padrão é a do registro de posse, na pasta do USUÁRIO LOGADO (o ownership.sh
# traduz o /home/<x> de quem escreveu o registro). Com --dir, é a que você passar: a do repo, ou a que o contém
# (--dir ~/projetos acha ~/projetos/<nome>).
#
# O padrão (D_SESSION_ACCESS_TMUX_MOSH_RESUME_BY_ID_1120 e D_SESSION_ONE_OWNERSHIP_REGISTRY_BY_NAME_1120, 2026-11-20,
# sobre D_SESSION_CAP_8_AND_TMUX_MIGRATION_1116):
#   · UMA sessão tmux por repo, com o NOME da sessão dona (o do registro de posse, que é o nome do repo): o mesmo nome
#     no tmux e no Claude Code. O acesso de fora é tmux + mosh.
#   · QUEM é dono e QUAL é o nome vêm do leitor único, .claude/utils/orchestration/ownership.sh (members.yaml de
#     origin/main + a lista privada de sessões donas). Nome fora do registro abre em ~/<nome>, e o preflight diz não.
#   · A RETOMADA É SEMPRE POR ID EXATO, nunca `--continue` (que pega «a última conversa da pasta», qualquer que seja).
#     Sem --resume, o id se resolve pelo NOME no estado do harness: (1) `claude agents --json`; (2) o transcript mais
#     recente da pasta cujo título é o nome. O escolhido é DITO. Dois candidatos = ambíguo: RECUSA (rc 5). Nenhum: só
#     abre sessão NOVA com --new, dito na linha (abrir nova sem querer perde o histórico da antiga).
#     A retomada leva só `--resume <id>` (mais o canal da campainha, onde o repo a declara, e o --mode se pedido): o
#     teste nativo de 2026-11-20 mediu que flag a mais na retomada de sessão de fundo abre uma CÓPIA com outro id e nome.
#     A campainha EXIGE a flag do canal (sem ela a sessão volta muda). Medido em 2026-11-20 (Claude Code 2.1.329, sessão
#     descartável num repo de brinquedo): `claude --bg --resume <sid> --dangerously-load-development-channels
#     server:doorbell` abriu CÓPIA (note: «the flags you passed started a copy as …»); `claude --resume <sid>` com a
#     mesma flag, INTERATIVO num tmux (o que este abridor faz), retomou o MESMO id e o mesmo nome, com o histórico.
#     Custo medido: o interativo para no aviso «Loading development channels» até alguém dar Enter no painel; depois
#     do --all, entre em cada sessão de campainha e confirme. Por isso este abridor nunca usa --bg.
#   · NUNCA DUAS SESSÕES NO MESMO CHECKOUT: `tmux new-session -A` só anexa; e, para criar, RECUSA (rc 3) se já há um
#     `claude` vivo com o cwd naquela pasta (fora do tmux ou noutra sessão tmux), ou se o id resolvido já está vivo
#     noutro lugar (a cópia escreveria no mesmo histórico: incidente de 2026-11-16). Nunca mata processo.
#   · PREFLIGHT na abertura: «este repo merja sozinho? sim|não, e por quê», pela parte estática da catraca do
#     ops/pr-merge-verified.sh, lida pelo ownership.sh (sem reimplementar aqui).
#   · COM --resume <id>, A PASTA VEM DO TRANSCRIPT daquele id (ou de --dir), nunca do registro de posse (2026-11-25):
#     é ali que a sessão trabalhava. O `claude --resume <id>` aceita qualquer pasta (procura no projeto atual e nas
#     worktrees dele, depois nos outros projetos, e só resolve se UM deles tiver o id: https://code.claude.com/docs/en/sessions,
#     lida em 2026-12-26), mas a doc não diz em que pasta a retomada por id roda: abrir na de nascimento evita a dúvida. E o registro é ambíguo para a sessão dona
#     de várias peças (a sessão de serviços casa 6 membros, e o abridor recusava). Sem --resume, o registro segue mandando;
#     quando ele não responde (rc 2: ambíguo ou ilegível), a pasta vem da conversa mais recente com o título, DITA.
#     O leitor do transcript é o ops/session-transcript.sh (o mesmo que o ops/onion-attach.sh usa).
#     ESCAPE DECLARADO: com --resume <id> E --dir <pasta>, os dois dados são do maestro e o transcript não se lê; a
#     conversa ilegível não recusa ali (quem responde é o `claude --resume`). O onion-attach confere os dois e recusa.
#   · O tmux NÃO sobrevive a reboot: depois de um, `--all` reabre as sessões donas do registro, cada uma pelo seu id
#     (no boot, pelo systemd do usuário: ops/session-boot.sh install). Cada sessão vive no PRÓPRIO servidor tmux
#     (`tmux -L <nome>`): a queda de um servidor leva só aquela sessão (2026-11-22: o servidor único levou cinco).
#     O core (kind: source, sem owner_session) fica FORA do --all por desenho deste passo: ele é quem roda o abridor;
#     abre-se à mão (`session-open.sh core`). Entrar no --all é decisão do maestro (2º passo da migração).
#     A sessão dona de VÁRIOS repos (a casa e os repos de serviço com a mesma owner_session) abre uma vez, na casa (o
#     membro cujo id é o nome); sem casa com pasta git, segue abrindo em cada pasta (SAC-811).
#   · A lista de peers do harness é obrigatória para CRIAR: a sessão de fundo não aparece no /proc como `claude`, e só a
#     lista diz que ela está viva neste checkout ou que o id já roda noutro lugar. Sem a lista, recusa (rc 3).
#   · «VIVA» TEM UMA REGRA SÓ (2026-11-24): .claude/utils/orchestration/session-liveness.sh, a mesma do baton-pulse.sh.
#     Viva = interativa listada, ou de fundo COM pid vivo (kill -0). O `state` do registro não decide: um registro de
#     fundo `blocked` sem pid, de dias antes, barrou a reabertura do core enquanto o pulso o dava como UNREACHABLE.
#   · FUNDO NATIVO E CÓPIA (2026-11-24, Claude Code 2.1.331): a tecla ← manda a sessão ao fundo como CÓPIA de id novo
#     (transcript com history-suppression/fork_inherit na 1ª linha) e o processo antigo morre. Se uma sessão viva é cópia
#     do id pedido, a recusa diz que a conversa já vive como <id> e não abre outra. Se a sessão viva é de fundo, a recusa
#     dá a receita: `claude attach <id>`, ou, para voltar ao tmux com o canal da campainha (a cópia de fundo nasce de um
#     `claude bg-spare` sem a flag do canal), `cd <raiz> && claude stop <id> && bash ops/session-open.sh <nome> --resume <id> --dir <pasta>`. A janela
#     `claude attach <id>` é um `claude` com o cwd na pasta: o abridor a reconhece pelo cmdline e manda fechá-la
#     antes. A receita só sai se a reabertura não seria recusada depois do stop (reopen_block): senão, diz o que impede.
#   · A CÓPIA DO /exit (SAC-831, medido 2x em 2026-12-05, Claude Code 2.1.337): o /exit com agente de fundo vivo também
#     manda a sessão ao fundo como cópia de id novo, e ela fica NO MESMO CHECKOUT. Com --resume <id>, a sessão de fundo
#     viva no checkout que é cópia (fork-of) do id pedido não cai mais na recusa genérica: a recusa dá o caminho exato,
#     `cd <raiz> && claude stop <cópia> && bash ops/session-open.sh <nome> --resume <id> --dir <pasta>`, que reabre o id PEDIDO, e o `claude rm` da
#     cópia só como passo opcional à parte (ele apaga a worktree da sessão, pela ajuda do claude)
#     (a mesma receita vale para a cópia de fundo do id que vive noutra pasta). O /meta:restart evita a cópia: lista o
#     TaskStop de cada agente em voo para a sessão rodar antes do /exit. Sem --resume (id pelo nome), a cópia no checkout
#     ainda cai na recusa genérica (o id não está resolvido naquele laço): passe o id com --resume.
#     Este abridor nunca roda stop, attach nem rm: só os imprime.
#   · TETO DE MEMÓRIA (SAC-1671, 2026-12-26: um teste chegou a 27 GB e o systemd fechou o escopo do tmux, com a sessão):
#     a sessão criada roda num escopo próprio (`systemd-run --user --scope`) com MemoryMax de 10G, mais 10% de swap; o cache
#     conta, mas o kernel o devolve antes de matar. SESSION_OPEN_MEMORY_MAX troca o teto (inteiro com M ou G, piso de 1G).
#     OOMPolicy=continue: no estouro morre um processo, não o escopo (só vale na criação dele: por isso não é o do tmux).
#     QUEM MORRE: o kernel escolhe o maior processo. Um comando que cresce sozinho morre, e a sessão segue; a soma de muitos
#     filhos pequenos pode levar o próprio claude. Aí a sessão fecha, e se reabre pelo --resume. Uma sessão que
#     estoura sozinha não derruba a máquina nem as outras; a soma dos tetos passa da RAM, e isso nada aqui limita. Marcar os comandos para morrerem antes do claude foi tentado e tirado: alcança também
#     os hooks, e hook que morre no meio não julga.
#     Sem systemd de usuário, ou se o teto não vale no escopo de teste, abre sem teto e diz. O --dry-run também cria esse escopo.
#
# Saída: 0 abriu/anexou/ensaiou · 2 uso, pasta inválida ou pasta de conversas ilegível (também com --new) · 3 recusa (sessão viva: duplicaria) · 4 tmux ou claude
# ausente, o tmux não criou a sessão, ou ela morreu ao nascer · 5 id não resolvido (ambíguo, ou nenhum sem --new).
# Este script só abre terminal: não lê .env, não toca serviço, não decide permissão (o modo vem de --mode, senão do
# que o Claude Code já tem configurado). Do transcript lê só a linha do título (customTitle), nunca a conversa.
# ===========================================================================
set -uo pipefail

HOME_DIR="${SESSION_OPEN_HOME:-${HOME}}"
PROC_DIR="${SESSION_OPEN_PROC:-/proc}"
TMUX_BIN="${SESSION_OPEN_TMUX:-tmux}"
CLAUDE_BIN="${SESSION_OPEN_CLAUDE:-claude}"
PROJECTS_DIR="${SESSION_OPEN_PROJECTS:-${HOME_DIR}/.claude/projects}"
OWNERSHIP="${SESSION_OPEN_OWNERSHIP:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.claude/utils/orchestration/ownership.sh}"
# a regra ÚNICA de «sessão viva» e a detecção da cópia (fork_inherit): a mesma que o baton-pulse.sh lê (2026-11-24)
LIVENESS="${SESSION_OPEN_LIVENESS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.claude/utils/orchestration/session-liveness.sh}"
TRANSCRIPT="${SESSION_OPEN_TRANSCRIPT:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/session-transcript.sh}"
OWN_ARGS=()
[ -n "${SESSION_OPEN_MEMBERS:-}" ] && OWN_ARGS+=(--members "${SESSION_OPEN_MEMBERS}")   # bancada: registro de fixture
OWN_ARGS+=(--home "${HOME_DIR}")
# «meu uid» para comparar o DONO de /proc/<pid>: um claude de OUTRA conta (cwd/environ ilegível por permissão) não pode
# ser a sessão desta conta naquela pasta, então é ignorado — sem isto o abridor travava (rc 3) por causa do processo
# alheio. SESSION_OPEN_UID é o substituto de teste (o /proc falso da bancada é todo do usuário do teste).
MY_UID="${SESSION_OPEN_UID:-$(id -u)}"
# janela, em segundos, em que dois transcripts com o mesmo nome contam como simultâneos (ambíguo)
AMBIG_SECS="${SESSION_OPEN_AMBIG_SECS:-120}"

MEM_MAX="${SESSION_OPEN_MEMORY_MAX:-10G}"
MEM_FLOOR="${SESSION_OPEN_MEMORY_FLOOR:-1024}"   # em M; só a bancada o baixa

say() { printf '%s\n' "$*"; }
die() { printf 'session-open: %s\n' "$1" >&2; exit "${2:-2}"; }

NAME="" DRY=0 ATTACH=1 RESUME="" MODE="" ALL=0 LIST=0 NEW=0 DIR_ARG=
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --no-attach) ATTACH=0 ;;
    --all) ALL=1 ;;
    --list) LIST=1 ;;
    --new) NEW=1 ;;
    --resume) shift; RESUME="${1:-}"; [ -n "${RESUME}" ] || die "--resume pede o id da sessão" ;;
    --dir) shift; DIR_ARG="${1:-}"; [ -n "${DIR_ARG}" ] || die "--dir pede a pasta" ;;
    --mode) shift; MODE="${1:-}"; [ -n "${MODE}" ] || die "--mode pede o modo de permissão" ;;
    --continue|-c) die "--continue não existe aqui: a retomada é sempre por id exato (D_SESSION_ACCESS_TMUX_MOSH_RESUME_BY_ID_1120). Sem --resume, o id se resolve pelo nome." ;;
    -*) die "opção desconhecida: $1" ;;
    *) [ -z "${NAME}" ] || die "um nome por vez (veio «${NAME}» e «$1»)"; NAME="$1" ;;
  esac
  shift
done
[ -z "${RESUME}" ] || [ "${NEW}" -eq 0 ] || die "--resume e --new se excluem"
ID_RE='^[A-Za-z0-9][A-Za-z0-9-]{7,63}$'
[ -z "${RESUME}" ] || [[ "${RESUME}" =~ ${ID_RE} ]] || die "id de sessão inválido: «${RESUME}»"
case "${MODE}" in ''|default|acceptEdits|plan|auto|dontAsk|bypassPermissions) ;; *) die "--mode fora da lista (default, acceptEdits, plan, auto, dontAsk, bypassPermissions): «${MODE}»" ;; esac

valid_name() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]]; }   # sem ponto: o tmux grava a.b como a_b e o has-session não acharia

# pids de `claude` cujo cwd é a pasta. $2 = "out" (fora de tmux) | "any". Erro de leitura NÃO vira «nenhum»: rc 2 —
# MAS só quando o processo é do MESMO dono (falha fechada real). Se o cwd/environ não se lê e o processo é de OUTRA
# conta (uid de /proc/<pid> ≠ MY_UID), ele é IGNORADO: não pode ser a sessão desta conta naquela pasta, e não deve
# travar o abridor. Dono indeterminado (stat falhou) também é falha fechada (rc 2).
claude_pids() {
  local dir="$1" want="$2" p comm cwd env puid out=""
  [ -d "${PROC_DIR}" ] || return 2
  for p in "${PROC_DIR}"/[0-9]*; do
    [ -r "${p}/comm" ] || continue
    comm="$(cat "${p}/comm" 2>/dev/null)" || continue
    [ "${comm}" = "claude" ] || continue
    puid="$(stat -c '%u' "${p}" 2>/dev/null)" || puid=""
    if ! cwd="$(readlink "${p}/cwd" 2>/dev/null)"; then
      [ -n "${puid}" ] && [ "${puid}" != "${MY_UID}" ] && continue  # cwd ilegível de OUTRO dono → ignora
      return 2  # cwd ilegível do mesmo dono (ou dono indeterminado) → não mede às cegas
    fi
    [ "${cwd}" = "${dir}" ] || continue
    if [ "${want}" = "out" ]; then
      if ! env="$(tr '\0' '\n' < "${p}/environ" 2>/dev/null)"; then
        [ -n "${puid}" ] && [ "${puid}" != "${MY_UID}" ] && continue  # environ ilegível de OUTRO dono → ignora
        return 2  # environ ilegível do mesmo dono → não mede às cegas
      fi
      grep -q '^TMUX=' <<< "${env}" && continue
    fi
    out="${out}${p##*/} "
  done
  printf '%s' "${out% }"
}

# o alvo de um `claude attach <id>` (a janela de uma sessão de fundo nativo), lido do cmdline do processo; rc 1 = não é
attach_target() {
  local a
  a="$(tr '\0' '\n' < "${PROC_DIR}/$1/cmdline" 2>/dev/null | sed -n '2,3p' | tr '\n' ' ')" || return 1
  case "${a}" in "attach "?*) a="${a#attach }"; a="${a% }"; [[ "${a}" =~ ^[A-Za-z0-9-]{4,64}$ ]] && { printf '%s' "${a}"; return 0; } ;; esac
  return 1
}

# UM SERVIDOR tmux POR SESSÃO (`tmux -L <nome>`): em 2026-11-22 o servidor único (o `default`) caiu e levou as
# cinco sessões de uma vez. Com um servidor por sessão, a queda de um leva só aquela. A sessão aberta antes desta
# mudança vive no servidor `default`: ela ainda é achada (e anexada lá), nunca duplicada. TMUX_SRV diz onde achou.
TMUX_SRV=""
has_tmux_session() {
  TMUX_SRV=""
  if "${TMUX_BIN}" -L "$1" has-session -t "=$1" 2>/dev/null; then TMUX_SRV="$1"; return 0; fi
  if "${TMUX_BIN}" has-session -t "=$1" 2>/dev/null; then TMUX_SRV="default"; return 0; fi
  return 1
}
# o comando de entrar, na forma que o maestro digita: servidor próprio (-L) ou o legado (default)
attach_hint() {
  if [ "${TMUX_SRV:-$1}" = default ]; then printf '%s attach -t %s' "${TMUX_BIN}" "$1"
  else printf '%s -L %s attach -t %s' "${TMUX_BIN}" "$1" "$1"; fi
}

# a lista de peers do harness, como TSV: sessionId kind state pid name cwd live short motivo (o classify do
# session-liveness.sh: campo vazio vira «-», porque o read com IFS de TAB funde tabs seguidos). rc 1 = não medida.
peers_tsv() {
  local j
  [ -f "${LIVENESS}" ] || return 1
  j="$(timeout 20 "${CLAUDE_BIN}" agents --json 2>/dev/null)" || return 1
  bash "${LIVENESS}" classify - <<< "${j}" 2>/dev/null
}
# viva = o veredito da regra única (session-liveness.sh): interativa listada, ou de fundo COM pid vivo. Até
# 2026-11-24 a regra daqui olhava o `state` e dava «viva» a um registro de fundo morto (blocked, sem pid), que o
# baton-pulse.sh dava como UNREACHABLE: a sessão do core não reabriu por causa dele.
peer_live() { [ "$1" = live ]; }
# o transcript de um id, em qualquer pasta de projeto (o id é único); rc 1 = não achado
transcript_of() { local f; for f in "${PROJECTS_DIR}"/*/"$1".jsonl; do [ -f "${f}" ] && { printf '%s' "${f}"; return 0; }; done; return 1; }
# ── A RECEITA QUE PARA E REABRE (KG-vps-710) ── para a sessão com `claude stop` e a reabre por aqui. Se a reabertura
# recusa, quem a seguiu fica sem as duas: por isso ela leva o cd (o caminho ops/ é relativo) e o --dir (sem ele, a pasta
# vem do transcript, e a de nascimento pode ter sumido ou ser subpasta). O cd vai à raiz do repo DESTE abridor, que pode
# não ser o da sessão; a pasta da sessão vai no --dir. As aspas são as do bilhete do restart-drain.sh; a forma difere: lá o
# cd vai à raiz do repo da sessão e o --dir só entra quando a pasta de nascimento não é essa raiz; aqui o --dir vai sempre.
# Nas duas, raiz não medida = o stop não vai encadeado.
OPENER_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)"
[ -f "${OPENER_ROOT}/ops/session-open.sh" ] || OPENER_ROOT=""
# aspas como as do shlex.quote: o que não é liso sai entre aspas simples, inerte em qualquer shell
sq() {
  local q="'\"'\"'"
  if [[ "$1" =~ ^[A-Za-z0-9@%+=:,./_-]+$ ]]; then printf '%s' "$1"; else printf "'%s'" "${1//\'/${q}}"; fi
}
# a raiz do repo que contém a pasta $1, que tem de existir; rc 1 = não medida
repo_top() {
  local p
  [[ "$1" = /* ]] && p="$(cd -- "$1" 2>/dev/null && pwd -P)" || return 1
  until is_repo "${p}"; do [ "${p}" != / ] || return 1; p="$(dirname -- "${p}")"; done
  printf '%s' "${p}"
}
# a pasta do --dir da receita. O --dir recebido (já resolvido em $3) só vale se é onde a sessão viva está (pasta $2): senão
# a receita pararia a sessão de um checkout e a reabriria em outro. Fora disso, a raiz de onde a conversa $1 nasceu e, se
# ela sumiu, a da pasta $2. Vazia = não medida
recipe_dir() {
  local row
  [ -n "${DIR_ARG}" ] && [ "$(repo_top "$2")" = "$3" ] && { printf '%s' "$3"; return 0; }
  row="$(bash "${TRANSCRIPT}" by-id "$1" --projects "${PROJECTS_DIR}" 2>/dev/null)" && repo_top "$(cut -f3 <<< "${row}")" && return 0
  repo_top "$2"
}
# o que faria este abridor RECUSAR a reabertura depois de a sessão $1 já ter parado: as mesmas recusas do open_one e do
# resolve_id, medidas antes. $1 sessionId a parar, $2 id a reabrir, $3 pasta. Imprime o motivo e o que fazer; vazio = livre.
# Lê PEERS (a lista já lida por quem chama), porque a sessão de fundo não aparece no /proc como claude
reopen_block() {
  local s k st p nm cw lv sh wy rt ct pids o own=" " wins="" other="" again="e rode este comando de novo"
  [[ "$2" =~ ${ID_RE} ]] || { printf 'o id «%s» não tem a forma de id de sessão: confira-o no claude agents' "$2"; return 0; }
  rt="$(transcript_of "$2")" || rt=""
  while IFS=$'\t' read -r s k st p nm cw lv sh wy; do
    [ -n "${s}" ] && peer_live "${lv}" || continue
    [ "${s}" = "$1" ] && [ "${k}" = background ] && { own="${own}${p} "; continue; }   # a que vai ser parada
    if [ "${s}" = "$2" ]; then
      printf 'a mesma conversa também está viva em «%s» (%s, cwd %s): encerre-a lá %s' "${nm}" "${k}" "${cw}" "${again}"; return 0
    elif [ "${cw}" != "-" ] && [ "$(realpath -m -- "${cw}")" = "$3" ]; then
      printf 'há outra sessão viva em %s, onde esta reabriria: «%s» (id %s, %s). Encerre-a, ou leve-a para uma worktree, %s' "$3" "${nm}" "${s}" "${k}" "${again}"; return 0
    elif [ -n "${rt}" ] && ct="$(transcript_of "${s}")" && bash "${LIVENESS}" fork-of "${ct}" "${rt}" 2>/dev/null; then
      printf 'a sessão «%s» (id %s, %s, cwd %s) é cópia viva da conversa que se reabriria: fique com ela, ou encerre-a %s' "${nm}" "${s}" "${k}" "${cw}" "${again}"; return 0
    fi
  done <<< "${PEERS}"
  pids="$(claude_pids "$3" any)" || { printf 'não li %s para saber se há outro claude em %s: confira à mão %s' "${PROC_DIR}" "$3" "${again}"; return 0; }
  for o in ${pids}; do
    [[ "${own}" = *" ${o} "* ]] && continue
    wins="${wins}${wins:+ }${o}"
    attach_target "${o}" >/dev/null || other="${other}${other:+ }${o}"
  done
  if [ -n "${other}" ]; then printf 'há outra sessão viva ali (pid %s), em %s, onde esta reabriria: encerre-a, ou leve-a para uma worktree, %s' "${other}" "$3" "${again}"
  elif [ -n "${wins}" ]; then printf 'há uma janela «claude attach» aberta em %s (pid %s): feche a janela antes %s, que aí dá a receita inteira' "$3" "${wins}" "${again}"; fi
}
# $1 id a parar, $2 nome, $3 id a reabrir, $4 pasta, $5 sessionId a parar. Raiz ou pasta não medida, ou com caractere de
# controle, ou reabertura que seria recusada: não encadeia. O critério: colada, a receita reabre a sessão, ou não a para
reopen_recipe() {
  local why
  if [ -z "${OPENER_ROOT}" ] || [ -z "$4" ] || [[ "${OPENER_ROOT}$4" =~ [[:cntrl:]] ]]; then
    printf '⚠️ não medi a raiz do repo, então não dou a parada e a reabertura numa linha só (a reabertura poderia recusar com a sessão já parada). Ache antes a pasta do repo da sessão; depois rode «claude stop %s» e, na pasta do repo deste abridor, «bash ops/session-open.sh %s --resume %s --dir <pasta do repo>»' "$(sq "$1")" "$2" "$(sq "$3")"
    return 0
  fi
  why="$(reopen_block "$5" "$3" "$4")"
  [ -z "${why}" ] || { printf '⚠️ não dou a receita ainda, porque a reabertura seria recusada com a sessão já parada: %s.' "${why}"; return 0; }
  printf 'cd %s && claude stop %s && bash ops/session-open.sh %s --resume %s --dir %s' "$(sq "${OPENER_ROOT}")" "$(sq "$1")" "$2" "$(sq "$3")" "$(sq "$4")"
}
# a receita da sessão de FUNDO NATIVO: entrar nela, ou trazê-la de volta ao tmux pelo abridor (que põe o canal da
# campainha: a cópia de fundo nasce de um `claude bg-spare` genérico, sem a flag do canal). $1 id curto, $2 sessionId, $3 nome,
# $4 pasta para o --dir (vazia = não medida)
bg_recipe() {
  printf 'É sessão de fundo nativo: entre nela com «claude attach %s»; para voltar ao tmux (e recuperar o canal da campainha): %s' "$(sq "$1")" "$(reopen_recipe "$1" "$3" "$2" "$4" "$2")"
}

# a receita da CÓPIA DE FUNDO do id pedido (SAC-831): o `/exit` com agente de fundo vivo (ou a tecla ←) manda a sessão
# ao fundo nativo como cópia de id novo, e a conversa original fica parada no id antigo. O caminho é parar a cópia e
# reabrir o id PEDIDO no tmux: depois do `claude stop`, a cópia não tem pid e a regra única de «viva» já não a conta, então
# o `claude rm` NÃO entra na cadeia. Ele só tira a cópia da lista, e a ajuda do `claude` (2.1.337) diz que ele também apaga
# a worktree da sessão: encadeado antes da reabertura, poderia apagar o checkout que se vai abrir (revisão isolada de
# 2026-12-06). Fica como passo opcional, à parte, com o risco dito. O que a cópia escreveu depois do fork fica só nela: a
# receita diz isso e dá o `attach` para quem quer continuar a cópia. $1 id curto da cópia, $2 sessionId dela, $3 nome,
# $4 id pedido, $5 pasta para o --dir (vazia = não medida). O id curto vem da lista do harness: fora da forma de id, vale o sessionId (que a lista também dá).
copy_recipe() {
  local c="$1"; [[ "${c}" =~ ^[A-Za-z0-9][A-Za-z0-9-]{3,63}$ ]] || c="$2"
  printf 'Para voltar ao tmux pelo id pedido: %s (ato seu: este abridor não roda stop; pela ajuda do claude, o stop guarda a conversa da cópia). Para tirar a cópia da lista depois, à parte: claude rm %s (a ajuda diz que ele apaga a worktree da sessão: confira antes que a cópia não divide a worktree que você vai usar). O que a cópia escreveu depois do fork fica só nela: para continuar a cópia em vez da original, claude attach %s.' "$(reopen_recipe "${c}" "$3" "$4" "$5" "$2")" "${c}" "${c}"
}
# o peer $1 é cópia (fork_inherit) do id do --resume? rc 0 é · 1 não é (ou sem --resume, ou transcript ausente) · 2 não medido
copy_of_resume() {
  local ct rt
  [ -n "${RESUME}" ] && [ "$1" != "${RESUME}" ] || return 1
  rt="$(transcript_of "${RESUME}")" && ct="$(transcript_of "$1")" || return 1
  bash "${LIVENESS}" fork-of "${ct}" "${rt}" 2>/dev/null   # o rc do fork-of é o rc daqui
}

# o último título (customTitle) de um transcript: só a linha do título, nunca a conversa
title_of() { grep -oE '"customTitle":"[^"]*"' "$1" 2>/dev/null | tail -1 | sed -E 's/^"customTitle":"//; s/"$//'; }

# nome + pasta → RID e RID_SRC. rc 0 achou · 1 nenhum · 2 pasta de conversas ilegível · 3 já vivo · 5 ambíguo. PEERS_NOTE diz se o harness não foi medido.
RID="" RID_SRC="" PEERS_NOTE="" PEERS=""
resolve_id() {
  local n="$1" dir="$2" hits ids cnt enc unread="" nun="" f t m best="" bestm=0 second=0 nhit=0
  RID="" RID_SRC=""
  if PEERS="$(peers_tsv)"; then PEERS_NOTE=""
  else
    # sem a lista não se vê sessão de fundo (o processo dela não se chama claude no /proc) nem id vivo noutro lugar
    say "session-open: não li a lista de peers do harness (${CLAUDE_BIN} agents --json): sem ela não sei se há sessão de fundo neste checkout ou se o id já está vivo noutro lugar. Não abro às cegas." >&2; return 3
  fi
  # nunca duas sessões no mesmo checkout: peer VIVO (qualquer nome) com o cwd nesta pasta. A sessão de fundo não aparece
  # no /proc como `claude` (o processo leva o nome da versão), então o /proc sozinho não a vê.
  local s k st p nm cw lv sh wy rt ct frc rcw
  while IFS=$'\t' read -r s k st p nm cw lv sh wy; do
    [ -n "${s}" ] && [ "${cw}" != "-" ] || continue
    [ "$(realpath -m -- "${cw}")" = "${dir}" ] || continue
    peer_live "${lv}" || continue
    # a cópia de fundo do MESMO id pedido no --resume (SAC-831, medido 2x em 2026-12-05): a recusa dá o caminho exato
    if [ "${k}" = background ]; then
      copy_of_resume "${s}"; frc=$?
      if [ "${frc}" -eq 0 ]; then
        say "session-open: a sessão viva «${nm}» (id ${s}, ${k}/${st}) neste checkout (${dir}) é CÓPIA de fundo da conversa ${RESUME} (fork_inherit: o /exit com agente de fundo vivo, ou a tecla ←, manda a sessão ao fundo com id novo). Não abro a 2ª sessão no checkout. $(copy_recipe "${sh}" "${s}" "${n}" "${RESUME}" "$(recipe_dir "${RESUME}" "${dir}" "${dir}")")" >&2; return 3
      fi
      [ "${frc}" -eq 2 ] && say "session-open: ⚠️ não medi se a sessão viva ${s} é cópia de ${RESUME} (o fork-of não mediu: transcript ilegível, ou cópia ainda sem mensagem herdada); sigo a recusa do checkout." >&2
    fi
    { say "session-open: a sessão «${nm}» (id ${s}, ${k}/${st}: ${wy}) já está viva neste checkout (${dir}): nunca duas sessões no mesmo checkout. $(if [ "${k}" = background ]; then bg_recipe "${sh}" "${s}" "${n}" "$(recipe_dir "${s}" "${cw}" "${dir}")"; else printf 'Entre nela, ou abra a 2ª numa worktree (claude --worktree).'; fi)" >&2; return 3; }
  done <<< "${PEERS}"
  if [ -n "${RESUME}" ]; then RID="${RESUME}"; RID_SRC="--resume"
  else
    hits="$(awk -F'\t' -v n="${n}" '$5 == n' <<< "${PEERS}")"
    if [ -n "${hits}" ]; then
      while IFS=$'\t' read -r s k st p nm cw lv sh wy; do
        peer_live "${lv}" && { say "session-open: a sessão «${n}» já está viva (id ${s}, ${k}${st:+/${st}}, cwd ${cw}): não abro outra cópia. $(if [ "${k}" = background ]; then bg_recipe "${sh}" "${s}" "${n}" "$(recipe_dir "${s}" "${cw}" "${dir}")"; else printf 'Entre nela: %s' "$(attach_hint "${n}")"; fi)" >&2; return 3; }
      done <<< "${hits}"
      ids="$(cut -f1 <<< "${hits}" | sort -u)"; cnt="$(wc -l <<< "${ids}")"
      if [ "${cnt}" -gt 1 ]; then say "session-open: o harness lista ${cnt} sessões paradas com o nome «${n}» ($(tr '\n' ' ' <<< "${ids}")): ambíguo, não escolho. Diga o id com --resume." >&2; return 5; fi
      RID="${ids}"; RID_SRC="claude agents --json"
    else
      enc="$(sed 's#[^A-Za-z0-9-]#-#g' <<< "${dir}")"
      # pasta que não se lê NÃO é «nenhuma conversa»: rc 2, também com --new (o --new só abre quando não há conversa, e
      # aqui não se sabe; o claude também não gravaria o histórico ali). A ausente de verdade segue «nenhuma» (KG-6)
      if ! projects_absent && ! dir_readable "${PROJECTS_DIR}"; then unread="${PROJECTS_DIR}"
      elif { [ -e "${PROJECTS_DIR}/${enc}" ] || [ -L "${PROJECTS_DIR}/${enc}" ]; } && ! dir_readable "${PROJECTS_DIR}/${enc}"; then unread="${PROJECTS_DIR}/${enc}"; fi
      [ -z "${unread}" ] || { say "session-open: não li a pasta de conversas ${unread}: não sei se já há conversa «${n}», e não abro às cegas, nem com --new. Confira a permissão dela (ou o link) e rode de novo." >&2; return 2; }
      if [ -d "${PROJECTS_DIR}/${enc}" ]; then
        while IFS= read -r f; do
          [ -n "${f}" ] || continue
          t="$(title_of "${f}")"; [ "${t}" = "${n}" ] || continue
          m="$(stat -c '%Y' "${f}" 2>/dev/null)" || continue
          nhit=$((nhit + 1))
          if [ -z "${best}" ]; then best="${f}"; bestm="${m}"; else second="${m}"; break; fi
        done < <(ls -1t "${PROJECTS_DIR}/${enc}"/*.jsonl 2>/dev/null | head -200)
      fi
      # conversa desta pasta que não se lê: sem outra que case, não é «nenhuma» (rc 2, também com --new); com outra, avisa
      nun="$(bash "${TRANSCRIPT}" unread "${dir}" --projects "${PROJECTS_DIR}" 2>/dev/null)" || { projects_absent && nun=0; }
      [[ "${nun}" =~ ^[0-9]+$ ]] || { say "session-open: não medi se há conversa ilegível em ${PROJECTS_DIR}/${enc} (leitor: ${TRANSCRIPT}): não abro às cegas." >&2; return 2; }
      if [ "${nun}" -gt 0 ]; then
        [ -n "${best}" ] || { say "session-open: não consegui ler ${nun} conversa(s) de ${dir}, e nenhuma das lidas tem o título «${n}»: não sei se ela já existe, e não abro às cegas, nem com --new. Confira a permissão dos arquivos em ${PROJECTS_DIR}/${enc} e rode de novo." >&2; return 2; }
        say "session-open: ⚠️ não consegui ler ${nun} conversa(s) de ${dir}: pode haver uma «${n}» mais recente entre elas." >&2
      fi
      [ -n "${best}" ] || return 1
      if [ "${nhit}" -gt 1 ] && [ $(( bestm - second )) -le "${AMBIG_SECS}" ]; then
        say "session-open: dois transcripts de ${dir} com o título «${n}» mudaram com menos de ${AMBIG_SECS} s de diferença: ambíguo (duas sessões com o mesmo nome?), não escolho. Diga o id com --resume." >&2; return 5
      fi
      RID="$(basename "${best}" .jsonl)"; RID_SRC="transcript mais recente com o título «${n}» ($(date -u -d "@${bestm}" +%Y-%m-%dT%H:%MZ 2>/dev/null || echo "${bestm}"))"
    fi
  fi
  # o id resolvido vem de fora (harness, nome de arquivo): só entra no comando se tiver a forma de id
  [[ "${RID}" =~ ${ID_RE} ]] || { say "session-open: o id resolvido para «${n}» não tem a forma de id de sessão («${RID}»): não o ponho no comando." >&2; return 5; }
  # o id escolhido não pode estar vivo noutro lugar (outro nome, outra pasta): a cópia escreveria no mesmo histórico
  hits="$(awk -F'\t' -v s="${RID}" '$1 == s' <<< "${PEERS}")"
  if [ -n "${hits}" ]; then
    while IFS=$'\t' read -r s k st p nm cw lv sh wy; do
      peer_live "${lv}" && { say "session-open: o id ${RID} já está vivo (nome «${nm}», ${k}${st:+/${st}}, cwd ${cw}): não abro outra cópia do mesmo histórico.$(if [ "${k}" = background ]; then printf ' '; bg_recipe "${sh}" "${s}" "${n}" "$(recipe_dir "${s}" "${cw}" "${dir}")"; fi)" >&2; return 3; }
    done <<< "${hits}"
  fi
  # a CÓPIA do id escolhido (por --resume ou pelo nome) está viva (fork_inherit): mandar a sessão ao fundo nativo dá a
  # ela um id NOVO, e o id antigo some da lista. Retomar o antigo abriria uma 2ª cópia da conversa que já vive. Medido em
  # 2026-11-24 (2.1.331): a 1ª linha do transcript da cópia é history-suppression/fork_inherit (com o ts do fork) e um
  # uuid herdado dela está na parte PRÓPRIA da origem (filha e irmã não casam: lá o uuid é herança). Cópia sem mensagem
  # herdada ainda: não medido, dito, e não barra.
  if rt="$(transcript_of "${RID}")"; then
    while IFS=$'\t' read -r s k st p nm cw lv sh wy; do
      [ -n "${s}" ] && [ "${s}" != "${RID}" ] && peer_live "${lv}" || continue
      ct="$(transcript_of "${s}")" || continue
      bash "${LIVENESS}" fork-of "${ct}" "${rt}" 2>/dev/null; frc=$?
      [ "${frc}" -eq 2 ] && { say "session-open: ⚠️ não medi se a sessão viva ${s} é cópia de ${RID} (o fork-of não mediu: transcript ilegível, ou cópia ainda sem mensagem herdada)." >&2; continue; }
      [ "${frc}" -eq 0 ] || continue
      # sem --dir, $dir é a pasta da conversa pedida; com ele, só o que se mede da conversa e da cópia
      rcw="${dir}"; [ -z "${DIR_ARG}" ] || rcw="${cw}"
      say "session-open: a conversa ${RID} já vive como ${s} («${nm}», ${k}${st:+/${st}}, cwd ${cw}): é cópia dela (fork_inherit; a sessão mandada ao fundo ganha id novo). Não abro outra cópia. $(if [ "${k}" = background ]; then copy_recipe "${sh}" "${s}" "${n}" "${RID}" "$(recipe_dir "${RID}" "${rcw}" "${dir}")"; else printf 'Entre nela.'; fi)" >&2; return 3
    done <<< "${PEERS}"
  fi
  return 0
}

# o preflight: a resposta do leitor único, numa linha
preflight() {  # $1 = nome ou pasta no registro
  local o rc
  if [ ! -f "${OWNERSHIP}" ]; then say "session-open: preflight — este repo merja sozinho? NÃO MEDIDO: leitor de posse ausente (${OWNERSHIP})"; return 0; fi
  o="$(bash "${OWNERSHIP}" merge-alone "$1" "${OWN_ARGS[@]}" 2>/dev/null)"; rc=$?
  case "${rc}" in
    0|1) say "session-open: preflight — este repo merja sozinho? ${o%%$'\t'*}: ${o#*$'\t'}" ;;
    *) say "session-open: preflight — este repo merja sozinho? NÃO MEDIDO: o leitor de posse falhou (rc ${rc}); trate como não" ;;
  esac
}

# nome → «nome-da-sessão<TAB>pasta<TAB>chave-do-registro», pelo leitor único; fora do registro, ~/<nome>
locate() {
  local n="$1" row rc
  if [ -f "${OWNERSHIP}" ]; then
    row="$(bash "${OWNERSHIP}" who "${n}" "${OWN_ARGS[@]}" 2>/dev/null)"; rc=$?
    if [ "${rc}" -eq 0 ]; then
      IFS=$'\t' read -r _id _k _o sn lp _v _r <<< "${row}"
      [ "${lp}" != "-" ] || die "«${n}» está no registro de posse, mas sem pasta conhecida (local_path ausente, ou a 4ª coluna da lista privada vazia): não adivinho"
      printf '%s\t%s\t%s\n' "${sn}" "${lp}" "${n}"; return 0
    fi
    # rc 2 (ambíguo ou ilegível): a pasta vem da conversa mais recente com o título, dita; sem conversa, recusa
    [ "${rc}" -eq 2 ] && { locate_by_title "${n}" && return 0
      die "o registro de posse não respondeu por «${n}» (ilegível ou ambíguo) e não achei, entre as conversas que consigo ler, uma com esse título que diga a pasta: rode bash ${OWNERSHIP} who ${n}, ou retome com --resume <id> [--dir <pasta>]"; }
  fi
  [ "${n}" = core ] && n="onion-evolve"
  printf '%s\t%s\t%s\n' "${n}" "${HOME_DIR}/${n}" "${n}"
}

# rc 2 do registro → a pasta da conversa MAIS RECENTE cujo último título é o nome (a que tem pasta de lançamento), dita
locate_by_title() {
  local n="$1" rows m id d _p last _t
  [ -f "${TRANSCRIPT}" ] || return 1
  rows="$(bash "${TRANSCRIPT}" by-title "${n}" --projects "${PROJECTS_DIR}" 2>/dev/null)" || return 1
  # conversas com o título nascidas em PASTAS diferentes: o mesmo nome em dois repos, não escolho (a mesma regra do
  # ops/onion-attach.sh); a regra de tempo fica com o resolve_id, que a aplica dentro da pasta escolhida
  if [ "$(awk -F'\t' '$3 != "-" { print $3 }' <<< "${rows}" | sort -u | wc -l)" -gt 1 ]; then
    say "session-open: há conversas com o título «${n}» em pastas diferentes: ambíguo, não escolho a pasta. Retome com --resume <id> (o onion-attach ${n} lista as opções)." >&2
    return 1
  fi
  while IFS=$'\t' read -r m id d _p last _t; do
    [ -n "${id}" ] && [ "${d}" != "-" ] || continue
    say "session-open: o registro de posse não respondeu por «${n}» (ambíguo ou ilegível); a pasta vem da conversa mais recente com esse título: ${d} (id ${id}, $(date -u -d "@${m}" +%Y-%m-%dT%H:%MZ 2>/dev/null || echo "${m}"))." >&2
    printf '%s\t%s\t%s\n' "${n}" "${d}" "${n}"; return 0
  done <<< "${rows}"
  return 1
}

# --resume <id>: a pasta vem de --dir ou do transcript DAQUELE id, nunca do registro (ambíguo para dona de várias peças).
# O nome da sessão vem do registro quando ele responde por um membro só; senão, é o nome dado.
locate_resume() {
  local n="$1" sn="$1" lp="-" row rc d m _id _p last _t
  if [ -f "${OWNERSHIP}" ]; then
    row="$(bash "${OWNERSHIP}" who "${n}" "${OWN_ARGS[@]}" 2>/dev/null)" && IFS=$'\t' read -r _id _k _o sn lp _v _r <<< "${row}"
  fi
  if [ -n "${DIR_ARG}" ]; then
    # a ordem do onion-attach: o nome digitado, a pasta do local_path, e só então a sessão dona (que pode ser dona de
    # vários repos: o nome dela não é o do repo de serviço pedido)
    d="$(pick_dir "${n}" "$([ "${lp}" = "-" ] || basename -- "${lp}")" "${sn}")"
    say "session-open: a pasta vem de --dir: ${d}." >&2
    printf '%s\t%s\t%s\n' "${sn}" "${d}" "${n}"; return 0
  fi
  [ -f "${TRANSCRIPT}" ] || die "leitor de transcript ausente (${TRANSCRIPT}): passe a pasta com --dir"
  # máquina sem ${PROJECTS_DIR} (nenhuma conversa ainda, nem o ~/.claude): rc 5 com a dica de --new e --dir, pela regra
  # do projects_absent; ancestral sem permissão ou pasta ilegível segue falha do leitor (rc 2)
  projects_absent && die "não achei o transcript do id ${RESUME}: nenhuma conversa nesta máquina (${PROJECTS_DIR} não existe; o Claude Code ainda não gravou conversa aqui). Para abrir uma NOVA:
  bash $(printf '%q' "${BASH_SOURCE[0]}") ${n} --new
Se o repo não estiver na pasta do usuário logado, acrescente --dir e a pasta dele." 5
  row="$(bash "${TRANSCRIPT}" by-id "${RESUME}" --projects "${PROJECTS_DIR}" 2>/dev/null)"; rc=$?
  case "${rc}" in
    0) ;;
    1) die "não achei o transcript do id ${RESUME} em ${PROJECTS_DIR}: confira o id, ou passe a pasta com --dir" 5 ;;
    5) die "o id ${RESUME} tem transcript em mais de uma pasta: ambíguo, não escolho; passe a pasta com --dir" 5 ;;
    *) die "o leitor de transcript falhou (rc ${rc}) para o id ${RESUME}: confira a permissão de ${PROJECTS_DIR}. Se você tem certeza do id e da pasta, o --dir <pasta> retoma sem ler o transcript" ;;
  esac
  IFS=$'\t' read -r m _id d tpath last _t <<< "${row}"
  # transcript sem `cwd` compatível com a pasta dele: tenta a pasta que o nome dá (registro de posse, conversa com o
  # título, ou o palpite ~/<nome>), mas SÓ a aceita se a codificação dela for a pasta do transcript (onde a sessão
  # nasceu; o `claude --resume <id>` acharia a conversa de outra pasta, mas o tmux abriria nela). Senão, recusa e pede --dir: nunca abre noutra pasta com rc 0.
  if [ "${d}" = "-" ]; then
    local loc ld tf; tf="$(basename "$(dirname "${tpath}")")"
    loc="$(locate "${n}" 2>/dev/null)" || die "o transcript do id ${RESUME} não grava a pasta onde a sessão nasceu, e o nome «${n}» não dá uma pasta: passe a pasta com --dir" 5
    ld="$(realpath -m -- "$(cut -f2 <<< "${loc}")")"
    [ "$(sed 's#[^A-Za-z0-9-]#-#g' <<< "${ld}")" = "${tf}" ] || die "o transcript do id ${RESUME} não grava a pasta onde a sessão nasceu, e a pasta que o nome «${n}» dá (${ld}) não é a do transcript (${tf}): passe a pasta com --dir" 5
    say "session-open: o transcript do id ${RESUME} não grava a pasta onde a sessão nasceu; uso ${ld}, conferida: a codificação dela é a pasta do transcript (${tf})." >&2
    printf '%s\n' "${loc}"; return 0
  fi
  say "session-open: a pasta da retomada vem do transcript do id ${RESUME}: ${d}$([ "${last}" = "${d}" ] || [ "${last}" = "-" ] || printf ' (o último cwd foi %s; retomo na pasta onde a conversa nasceu)' "${last}")." >&2
  printf '%s\t%s\t%s\n' "${sn}" "${d}" "${n}"
}

# «nenhuma conversa nesta máquina»: a pasta de projetos e as ancestrais que faltam não existem (nem como link) e a 1ª
# ancestral que existe é uma pasta que se atravessa (a avó atravessável com o ~/.claude ausente é o cenário do maestro,
# KG-6). Ancestral sem permissão (o -e dá falso também aí) ou pasta ilegível não é ausência. A mesma regra do
# ops/onion-attach.sh.
projects_absent() {
  local p="${PROJECTS_DIR}"
  while [ ! -e "${p}" ] && [ ! -L "${p}" ]; do
    case "${p}" in /|.) return 1 ;; esac
    p="$(dirname -- "${p}")"
  done
  [ "${p}" != "${PROJECTS_DIR}" ] && [ -d "${p}" ] && [ -x "${p}" ]
}

dir_readable() { [ -d "$1" ] && [ -r "$1" ] && [ -x "$1" ]; }

# --dir: a pasta do repo, ou a que o contém (<pasta>/<nome>). A pasta que já é repo vence; senão, o 1º nome dado que é
# repo dentro dela (a mesma ordem do ops/onion-attach.sh). Sem nenhum, devolve a dada, e o open_one recusa com ela.
is_repo() { [ -d "$1/.git" ] || [ -f "$1/.git" ]; }
pick_dir() {
  local c
  is_repo "${DIR_ARG}" && { printf '%s' "${DIR_ARG}"; return 0; }
  for c in "$@"; do [ -n "${c}" ] && is_repo "${DIR_ARG}/${c}" && { printf '%s' "${DIR_ARG}/${c}"; return 0; }; done
  printf '%s' "${DIR_ARG}"
}

# o prefixo que põe a sessão num escopo com teto, em CAP; vazio (e dito) quando um escopo de teste igual não nasce
CAP=""
memory_cap() {
  local mb="${MEM_MAX%[MG]}" run ram
  [[ "${MEM_MAX}" =~ ^[1-9][0-9]{0,5}[MG]$ ]] || die "SESSION_OPEN_MEMORY_MAX inválido: «${MEM_MAX}» (inteiro com M ou G, como 10G)"
  [ "${MEM_MAX}" = "${mb}M" ] || mb=$((mb * 1024))
  [ "${mb}" -ge "${MEM_FLOOR}" ] || die "SESSION_OPEN_MEMORY_MAX inválido: «${MEM_MAX}» fica abaixo do piso de ${MEM_FLOOR}M"
  ram="$(awk '/^MemTotal:/ { print int($2 / 1024) }' "${PROC_DIR}/meminfo" 2>/dev/null)"
  CAP=""
  run=(systemd-run --user --scope --quiet --collect -p "MemoryMax=${MEM_MAX}" -p "MemorySwapMax=$((mb / 10))M" -p OOMPolicy=continue --)
  # o systemd aceita calado o limite que o cgroup não aplica: quem prova é o memory.max do próprio escopo
  if ! timeout 10 "${run[@]}" sh -c 'read -r m < "/sys/fs/cgroup$(sed -n s/^0:://p /proc/self/cgroup)/memory.max" && [ "$m" = "$1" ]' _ $((mb * 1048576)) >/dev/null 2>&1; then
    say "session-open: ⚠️ sem teto de memória: o systemd de usuário não respondeu, ou o limite não vale no escopo dele (systemd-run --user --scope)."
    return 0
  fi
  CAP="${run[*]} "
  say "session-open: teto de memória da sessão: ${MEM_MAX} (SESSION_OPEN_MEMORY_MAX troca). No estouro morre o maior processo dela; se for o claude, reabra com --resume."
  [ -z "${ram}" ] || [ "${mb}" -le "${ram}" ] || say "session-open: ⚠️ o teto ${MEM_MAX} passa da RAM (${ram}M): ele não protege a máquina."
}
open_one() {  # $1 = nome, $2 = anexar (1|0), $3 = pasta (opcional: --all já a sabe)
  local n="$1" attach="$2" dir="${3:-}" key cmd out rc loc
  valid_name "${n}" || die "nome inválido: «${n}» (letras, dígitos, ponto, hífen e sublinhado)"
  if [ -z "${dir}" ]; then
    if [ -n "${RESUME}" ] || [ -n "${DIR_ARG}" ]; then loc="$(locate_resume "${n}")" || exit $?; else loc="$(locate "${n}")" || exit $?; fi
    IFS=$'\t' read -r n dir key <<< "${loc}"
  else key="${n}"; fi
  valid_name "${n}" || die "nome de sessão inválido no registro: «${n}»"
  dir="$(realpath -m -- "${dir}")"   # o /proc dá o cwd canônico: barra final ou `..` no registro furariam a comparação
  [ -d "${dir}/.git" ] || [ -f "${dir}/.git" ] || die "«${dir}» não é um repositório git: o nome da sessão é o nome do repo. O repo está noutra pasta? Passe-a: --dir <pasta>"

  preflight "${key}"
  if has_tmux_session "${n}"; then
    say "session-open: a sessão tmux «${n}» já existe — anexo, não crio outra."
    # --dir não muda a pasta de uma sessão viva: dito, como o --mode no onion-attach, nunca ignorado calado
    if [ -n "${DIR_ARG}" ]; then
      local sp; sp="$(if [ "${TMUX_SRV}" = default ]; then "${TMUX_BIN}" display-message -p -t "=${n}" '#{session_path}'; else "${TMUX_BIN}" -L "${n}" display-message -p -t "=${n}" '#{session_path}'; fi 2>/dev/null)"
      [ -n "${sp}" ] && [ "$(realpath -m -- "${sp}")" = "${dir}" ] \
        || say "session-open: ⚠️ «${n}» está viva$([ -z "${sp}" ] || printf ' em %s' "${sp}"): --dir ${dir} não se aplica (a pasta é a do processo que já roda$([ -n "${sp}" ] || printf '; não medi qual')). Para outra pasta: /exit nela e rode de novo com --dir."
    fi
    # a sessão tmux existe, mas pode haver OUTRA cópia fora dela (aberta à mão num terminal): avisa, não mata. Lacuna
    # NOMEADA se não deu para medir um processo do MESMO dono (rc 2), em vez de engolir o erro em silêncio.
    out="$(claude_pids "${dir}" out)"; rc=$?
    if [ "${rc}" -ne 0 ]; then
      say "session-open: ⚠️ não deu para medir se há um claude do mesmo dono em ${dir} fora do tmux (${PROC_DIR} ilegível) — confira à mão."
    elif [ -n "${out}" ]; then
      say "session-open: ⚠️ há também um claude em ${dir} FORA do tmux (pid ${out}): se for a mesma sessão, dê /exit lá e fique só com a do tmux."
    fi
    # e a sessão de FUNDO viva no checkout, que o /proc não vê como claude: aviso (anexar não abre uma 2ª)
    local pl; pl="$(peers_tsv)" || say "session-open: ⚠️ não li a lista de peers do harness: não sei se há sessão de fundo viva em ${dir}."
    while IFS=$'\t' read -r _s _k _st _p _nm _cw _lv _sh _wy; do
      [ -n "${_s}" ] && [ "${_k}" = background ] && [ "${_cw}" != "-" ] && [ "$(realpath -m -- "${_cw}")" = "${dir}" ] || continue
      peer_live "${_lv}" && say "session-open: ⚠️ há também a sessão de fundo «${_nm}» (id ${_s}) viva em ${dir}: duas no mesmo checkout; pare uma (claude stop ${_sh}) ou leve-a para uma worktree."
    done <<< "${pl}"
  else
    # nunca duas sessões no mesmo checkout: QUALQUER claude vivo com o cwd na pasta (fora do tmux ou noutra sessão tmux)
    out="$(claude_pids "${dir}" any)"; rc=$?
    [ "${rc}" -eq 0 ] || die "não li ${PROC_DIR} para saber se já há um claude em ${dir}: não abro às cegas" 3
    if [ -n "${out}" ]; then
      local o2; o2="$(claude_pids "${dir}" out)"
      [ $? -eq 0 ] || die "já há um claude vivo em ${dir} (pid ${out}) e não li se ele está num tmux (${PROC_DIR} ilegível): não abro às cegas" 3
      if [ -n "${o2}" ]; then
        # a janela `claude attach <id>` de uma sessão de FUNDO NATIVO também é um `claude` com o cwd na pasta (medido em
        # 2026-11-24: o maestro anexado à cópia de fundo do core). Dar /exit nela não para a sessão: a mensagem é a do fundo.
        local ap at; at=""
        for ap in ${o2}; do at="$(attach_target "${ap}")" && break; done
        if [ -n "${at}" ]; then
          local arow afull alv acw _pt; _pt="$(peers_tsv)"; PEERS="${_pt}"; arow="$(awk -F'\t' -v x="${at}" '$8 == x || $1 == x { print $1 "\t" $7 "\t" $6; exit }' <<< "${_pt}")"
          IFS=$'\t' read -r afull alv acw <<< "${arow}"
          # a janela pode sobrar depois de um `claude stop`: se a lista não dá a sessão como VIVA, a receita do fundo
          # viraria laço (stop → abridor → a mesma recusa). Aí o que sobra é fechar a janela.
          [ -n "${arow}" ] && [ "${alv}" = live ] || die "o claude em ${dir} fora do tmux (pid ${ap}) é a janela «claude attach ${at}», mas a lista de peers não dá essa sessão como viva: feche a janela (Ctrl+C ou /exit nela) e rode este comando de novo." 3
          die "o claude vivo em ${dir} fora do tmux (pid ${ap}) é a janela «claude attach ${at}» de uma sessão de fundo nativo: a sessão vive no fundo, não ali. $(bg_recipe "${at}" "${afull}" "${n}" "$(recipe_dir "${afull}" "${acw}" "${dir}")")" 3
        fi
        die "já há um claude vivo em ${dir} FORA do tmux (pid ${o2}). Abrir outro duplica a sessão no checkout. Vá à janela dele, dê /exit, e rode este comando de novo." 3
      fi
      die "já há um claude vivo em ${dir} (pid ${out}), noutra sessão tmux ou de outra conta, não na «${n}»: nunca duas sessões no mesmo checkout. Entre nela (bash ops/session-open.sh --list) ou dê /exit lá; a 2ª sessão de trabalho vai para uma worktree (claude --worktree)." 3
    fi
    resolve_id "${n}" "${dir}"; rc=$?
    [ -z "${PEERS_NOTE}" ] || say "session-open: ℹ️  ${PEERS_NOTE}"
    case "${rc}" in
      0) say "session-open: retomo «${n}» pelo id exato ${RID} (fonte: ${RID_SRC})."
         cmd="$(printf '%q --resume %q' "${CLAUDE_BIN}" "${RID}")" ;;
      1) [ "${NEW}" -eq 1 ] || die "não achei sessão com o nome «${n}» (harness e transcripts de ${dir}): para abrir uma NOVA, rode de novo com --new; para retomar outra, --resume <id>. Nunca --continue." 5
         say "session-open: nenhuma sessão «${n}» achada; abro NOVA (--new)."
         cmd="$(printf '%q --name %q' "${CLAUDE_BIN}" "${n}")" ;;
      *) exit "${rc}" ;;
    esac
    [ -n "${MODE}" ] && cmd="${cmd} --permission-mode $(printf '%q' "${MODE}")"
    # o canal da campainha só entra onde o repo a declara
    if [ -f "${dir}/.mcp.json" ] && grep -q '"doorbell"' "${dir}/.mcp.json"; then
      cmd="${cmd} --dangerously-load-development-channels server:doorbell"
    fi
    memory_cap; cmd="${CAP}${cmd}"
    TMUX_SRV="${n}"
    if [ "${DRY}" -eq 1 ]; then
      say "ensaio: ${TMUX_BIN} -L ${n} new-session -d -s ${n} -c ${dir} '${cmd}'"
    else
      "${TMUX_BIN}" -L "${n}" new-session -d -s "${n}" -c "${dir}" "${cmd}" || die "o tmux não criou a sessão «${n}»" 4
      sleep 1   # o new-session dá 0 mesmo quando o comando morre ao nascer; aqui só se vê a morte no 1º segundo
      "${TMUX_BIN}" -L "${n}" has-session -t "=${n}" 2>/dev/null || die "a sessão «${n}» morreu ao nascer. Veja o erro rodando à mão, em ${dir}: ${cmd}" 4
      say "session-open: criada a sessão tmux «${n}» em ${dir}, no servidor próprio (-L ${n})."
    fi
  fi

  [ "${attach}" -eq 1 ] || { say "session-open: para entrar: $(attach_hint "${n}")"; return 0; }
  if [ "${DRY}" -eq 1 ]; then say "ensaio: $(attach_hint "${n}")"; return 0; fi
  # dentro de um tmux só se troca de sessão no MESMO servidor; noutro servidor, o caminho é sair e anexar
  if [ -n "${TMUX:-}" ]; then say "session-open: você está dentro de um tmux; saia (Ctrl-b d) e rode: $(attach_hint "${n}")"; return 0; fi
  if [ "${TMUX_SRV}" = default ]; then "${TMUX_BIN}" attach -t "=${n}"; else "${TMUX_BIN}" -L "${n}" attach -t "=${n}"; fi
}

# toda sessão dona do registro de posse (members.yaml + lista privada) → «nome<TAB>pasta», só as que TÊM pasta git;
# a que não tem é DITA no stderr, nunca some em silêncio
roster() {
  local rows id sn lp via
  [ -f "${OWNERSHIP}" ] || die "leitor de posse ausente (${OWNERSHIP}): sem o registro não sei o que reabrir" 2
  rows="$(bash "${OWNERSHIP}" list "${OWN_ARGS[@]}")" || die "o leitor de posse falhou: sem o registro não sei o que reabrir" 2
  while IFS=$'\t' read -r id sn lp via; do
    [ -n "${id}" ] || continue
    valid_name "${sn}" || { printf 'session-open: pulo %s: nome de sessão inválido («%s»)\n' "${id}" "${sn}" >&2; continue; }
    if [ "${lp}" = "-" ]; then printf 'session-open: pulo «%s» (%s): pasta desconhecida no registro\n' "${sn}" "${via}" >&2; continue; fi
    [ -d "${lp}/.git" ] || [ -f "${lp}/.git" ] || { printf 'session-open: pulo «%s»: %s não é repo git nesta máquina\n' "${sn}" "${lp}" >&2; continue; }
    printf '%s\t%s\t%s\n' "${sn}" "${lp}" "${id}"
  done <<< "${rows}" | awk -F'\t' 'BEGIN{OFS="\t"} { r[NR] = $0; sn[NR] = $1; if ($3 == $1) home[$1] = 1 }
    # a sessão dona de vários repos abre na CASA dela (o membro cujo id é o nome), nunca no repo de serviço (SAC-811)
    END { for (i = 1; i <= NR; i++) { split(r[i], f, "\t"); if (!(f[1] in home) || f[3] == f[1]) print f[1], f[2] } }' | sort -u
}

command -v "${TMUX_BIN}" >/dev/null 2>&1 || die "tmux ausente (${TMUX_BIN})" 4
[ "${DRY}" -eq 1 ] || command -v "${CLAUDE_BIN}" >/dev/null 2>&1 || die "claude ausente (${CLAUDE_BIN})" 4

if [ "${LIST}" -eq 1 ]; then
  [ -z "${DIR_ARG}" ] || die "--list não leva --dir: a lista sai do registro de posse"
  names="$(roster)" || exit $?
  printf '%-22s %-16s %-18s %s\n' "nome" "tmux (servidor)" "claude (pid)" "pasta"
  while IFS=$'\t' read -r n d; do
    [ -n "${n}" ] || continue
    if has_tmux_session "${n}"; then t="${TMUX_SRV}"; else t="não"; fi
    p="$(claude_pids "${d}" any)" || p="NÃO MEDIDO"
    printf '%-22s %-16s %-18s %s\n' "${n}" "${t}" "${p:--}" "${d}"
  done <<< "${names}"
  exit 0
fi

if [ "${ALL}" -eq 1 ]; then
  [ -z "${NAME}" ] || die "--all não leva nome"
  [ -z "${RESUME}" ] || die "--all não leva --resume: cada sessão se resolve pelo próprio nome"
  [ -z "${DIR_ARG}" ] || die "--all não leva --dir"
  names="$(roster)" || exit $?
  [ -n "${names}" ] || die "nenhuma sessão dona com pasta no registro de posse" 2
  worst=0
  while IFS=$'\t' read -r n d; do
    [ -n "${n}" ] || continue
    ( open_one "${n}" 0 "${d}" ); r=$?
    [ "${r}" -gt "${worst}" ] && worst="${r}"
  done <<< "${names}"
  exit "${worst}"
fi

[ -n "${NAME}" ] || die "uso: session-open.sh <nome> [--dry-run] [--no-attach] [--resume <id> | --new] [--dir <pasta>] [--mode <modo>] | --all | --list"
open_one "${NAME}" "${ATTACH}"
