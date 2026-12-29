#!/usr/bin/env bash
# tm.sh — dispatcher EXECUTÁVEL do task manager: `tm.sh <capability> [args]`.
#
# Por que existe (SAC-65, fatia 1, 2026-10-11): até aqui o adapter era só prosa (adapters/<p>.md) e a
# declaração (adapters/<p>.capabilities.tsv). Não havia executável, e a sessão principal operava o Linear
# com scripts GraphQL avulsos fora do repo — o mesmo cliente reescrito a cada sessão. Este dispatcher
# resolve o provider ativo e entrega o verbo ao executável dele (adapters/<p>.py | adapters/<p>.sh).
#
# Uso:
#   tm.sh --capabilities                 → verbos que o executável do provider ativo implementa (um por linha)
#   tm.sh item.read SAC-65              → leitura COMPLETA (comentários, atividade, hierarquia, anexos); --lean = enxuta
#   tm.sh attachment.list SAC-65  ·  tm.sh attachment.read SAC-65 <n>  ·  tm.sh attachment.add SAC-65 <arquivo>
#   tm.sh activity.list SAC-65  ·  tm.sh hierarchy.context SAC-65  ·  tm.sh inline.refs SAC-65
#   tm.sh comment.add SAC-65 "texto em markdown"   (ou --body-file <arquivo>)
#   tm.sh status.transition SAC-65 <nomeDoEstado|stateId>
#     → Done com o ciclo da casa aberto (engineer-cycle.sh) sai rc 1, com o card intocado; estado do ciclo ilegível, rc 2 (SAC-1733)
#   tm.sh item.create --title T --origin pedido|achado|ideia|subtarefa [--description D] [--project P] [--parent ID] [--assignee P] [--requester P] (--related <ids> | --no-match "<termos>") [--replaces <ID> --replaced-read "<razão>"] [--security "<razão>"] [--node <arquivo.kg.yaml#ID>]
#     → busca antes de abrir: sem uma das duas flags, busca nos cards e nos grafos e sai rc 1 (create-search-gate.py)
#     → a origem é obrigatória, e com saldo de 7 d positivo o card [core] de achado/ideia em P3/P4 só abre com --replaces
#       ou prioridade 1/2 (freio de entrada, SAC-1295; o saldo é o backlog-balance.py). Repo com
#       ops/backlog-brake-owners.txt (core-only) freia todo dono, e o --replaces fecha o card trocado depois que o novo
#       nasce e pede sempre --replaced-read "<razão>" (li, não é segurança nem pedido). Card de segurança é isento: declare com
#       --security "<razão>" (SAC-1655)
#     → o card nasce com nó no grafo (card-node.py, SAC-1244); --node liga ao nó que o gerou e vale no subtask_create
#   tm.sh item.archive SAC-65 [--dry-run] [--allow-open "<motivo>"]   (idempotente; card aberto recusa sem --allow-open, SAC-1295)
#   tm.sh item.unarchive SAC-65 [--dry-run] (desfaz o arquivamento; idempotente)
#   tm.sh item.list [--state N] [--state-type completed,canceled] [--older-than-days N] [--team KEY] [--project P] [--include-archived] [--with-description] [--limit N]
#   tm.sh estimate.points SAC-65 5|--clear   ·   tm.sh estimate.points_read SAC-65   ·   tm.sh due_date.set SAC-65 2026-11-30|--clear --set-by "quem" [--note "texto"]
#   tm.sh sync [--dry-run]   → sobe ao provider o que ficou no kg local pela recusa por cota (quota-fallback.py); rc 3 = ficou pendência para retentar (cota ou falha transitória; a saída diz qual)
#   tm.sh search.query "<texto>"   ·   tm.sh project.list   ·   tm.sh hierarchy.subtask_list SAC-65
#   tm.sh assignee.set SAC-65 <e-mail|id|me>|--clear   ·   tm.sh assignee.list [SAC-65]   ·   tm.sh watcher.add SAC-65 <pessoa>
#   tm.sh assignee.unassigned [--team KEY] [--format tsv|json]   (medidor: rc 0 nenhum, 3 achado)
#   tm.sh item.create … --assignee <pessoa> --requester <pessoa>   (sem --assignee: aviso; TM_ASSIGNEE_GUARD=refuse recusa)
# Os verbos são os ids do vocabulário de interface.md §Capacidades.
#
# Saída: JSON em stdout · erros em pt-BR em stderr · rc 0 ok, 1 erro do provedor (HTTP, GraphQL com
# `errors`, entidade não achada) ou recusa do portão de busca do item.create (JSON com "gate": "create-search"),
# 2 uso/configuração (inclusive provider sem executável, ou cota sem o kg_store para gravar local) ou LACUNA da busca, 3 do `sync`: ficou pendência para retentar (cota, ou falha transitória de relação; o `stopped` da saída diz qual),
# e do medidor `assignee.unassigned` (exceção abaixo), 4 do `item.create --replaces`: o card novo FOI criado e o trocado não fechou.
# Exceção declarada: o medidor `assignee.unassigned` sai TSV por padrão (`--format json` para JSON) e rc 3 quando acha
# item sem responsável (0 = nenhum); medição que parou antes do fim sem achado é rc 1, nunca 0 (interface.md §Pessoas).
#
# Teto do provider remoto (SAC-1294): no Linear, item.create, hierarchy.subtask_create e comment.add recusados por COTA
# gravam no kg local e saem rc 0 com `"pending_sync": true` e o id KG-<n>. Outro erro segue falhando como sempre.
#
# Provider: `env-check.sh --provider` (ambiente primeiro, depois o .env). Nunca troca de provider por
# conta própria: provider sem executável sai com exit 2 nomeando o que falta.
# Segredo: o .env NÃO é carregado nem executado aqui. O dispatcher só aponta o caminho em TM_ENV_FILE, e o
# executável lê dele, COMO DADO, só a chave do próprio provider (mesma regra do env-check.sh). Numa worktree
# sem .env, usa o .env da árvore principal (git common dir) — onde o maestro o mantém.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

resolve_env_file() {
  [ -n "${TM_ENV_FILE:-}" ] && { printf '%s' "${TM_ENV_FILE}"; return; }
  local top common
  top="$(git -C "${PWD}" rev-parse --show-toplevel 2>/dev/null || pwd)"
  if [ -f "${top}/.env" ]; then printf '%s' "${top}/.env"; return; fi
  common="$(git -C "${PWD}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [ -n "${common}" ] && [ -f "$(dirname "${common}")/.env" ]; then printf '%s' "$(dirname "${common}")/.env"; return; fi
  printf '%s' "${top}/.env"
}

ENV_FILE="$(resolve_env_file)"
export TM_ENV_FILE="${ENV_FILE}"

provider="$(bash "${HERE}/env-check.sh" --env "${ENV_FILE}" --provider 2>/dev/null || true)"
case "${provider}" in
  ""|ausente)
    echo "tm: TASK_MANAGER_PROVIDER ausente (nem no ambiente, nem em ${ENV_FILE}) — rode /meta:setup-integration" >&2; exit 2 ;;
  ilegivel)
    echo "tm: ${ENV_FILE} existe mas está ilegível (sandbox ou permissão): não dá para saber o provider. Confira o sandbox, ou declare TASK_MANAGER_PROVIDER no ambiente." >&2; exit 2 ;;
  invalido)
    echo "tm: TASK_MANAGER_PROVIDER inválido — rode /meta:setup-integration" >&2; exit 2 ;;
  none)
    echo "tm: provider 'none' — não há task manager remoto para operar (modo offline, @task-specialist)" >&2; exit 2 ;;
esac

exe=""
if [ -f "${HERE}/adapters/${provider}.py" ]; then exe="py"
elif [ -f "${HERE}/adapters/${provider}.sh" ]; then exe="sh"; fi
if [ -z "${exe}" ]; then
  echo "tm: o provider ativo '${provider}' ainda não tem executável — falta adapters/${provider}.py (ou .sh)." >&2
  echo "    Hoje só há a prosa (adapters/${provider}.md) e a declaração (adapters/${provider}.capabilities.tsv). Não troco de provider por conta própria." >&2
  exit 2
fi

# O aviso de card mudado (KG-vps-762): depois de um verbo que muda card, troca o arquivo ${XDG_STATE_HOME:-~/.local/state}/onion/tm/changed
# (0600, vazio), e quem mostra cards sabe que é hora de reler. É cortesia: falha aqui nunca muda o rc nem a saída do verbo.
notify_changed() {
  local dir tmp
  [ -n "${XDG_STATE_HOME:-}${HOME:-}" ] || return 0
  [ -z "${TM_CARD_NODES_ROOT:-}" ] || return 0   # nós noutra pasta (bancada): o card não é o que a cena real mostra
  dir="${XDG_STATE_HOME:-${HOME:-}/.local/state}/onion/tm"
  { mkdir -p "${dir}" && tmp="$(mktemp "${dir}/.changed.XXXXXX")"; } 2>/dev/null || return 0
  { chmod 600 "${tmp}" && mv -fT "${tmp}" "${dir}/changed"; } 2>/dev/null || rm -f "${tmp}" 2>/dev/null
  return 0
}
# Troca de processo, como sempre foi; o verbo que muda o que a cena mostra fica como filho, para avisar depois que ele termina.
# Matar o tm.sh tem de parar o verbo, como no exec: o setpriv faz o núcleo matar o filho quando o pai morre, até por SIGKILL.
# Limites: onde não há setpriv com --pdeathsig (fora do Linux), o verbo em curso termina sozinho. INT ou QUIT mandado só ao pid do
# tm.sh não para o verbo: o bash espera o filho, e sai com o rc dele. Ctrl+C e `timeout -s INT` vão ao grupo, e param.
run_verb() {  # <verbo> <comando...>
  local verb="$1" rc=0; shift
  local -a tie=()
  case "${verb}" in
    status.transition|item.update|priority.set|due_date.set|sync|hierarchy.subtask_create|item.archive|item.unarchive) ;;
    *) exec "$@" ;;
  esac
  setpriv --pdeathsig KILL true 2>/dev/null && tie=(setpriv --pdeathsig KILL)
  ${tie[@]+"${tie[@]}"} "$@" || rc=$?
  case "${verb}:${rc}" in *:0|sync:*) notify_changed ;; esac   # o sync que parou no meio já subiu parte dos cards
  exit "${rc}"
}

if [ $# -eq 0 ]; then
  echo "uso: tm.sh --capabilities | <capability> [args]   (provider ativo: ${provider})" >&2; exit 2
fi

# Buscar antes de abrir card (SAC-1233): todo item.create passa pelo portão, que busca nos cards e nos grafos e
# exige --related ou --no-match declarado. Mora aqui, e não num hook, porque o dispatcher é o ponto que TODO
# chamador atravessa (sessão, script, comando) em todo provedor com executável. Contrato no cabeçalho do portão.
if [ "$1" = "item.create" ]; then
  command -v python3 >/dev/null 2>&1 || { echo "tm: python3 ausente — o portão do item.create exige python3" >&2; exit 2; }
  # card criado: aponta o próximo passo em stderr (SAC-590); o JSON do stdout e o rc saem como vieram
  rc=0; out="$(python3 -I -B "${HERE}/create-search-gate.py" "${provider}" "${exe}" "${HERE}/adapters/${provider}.${exe}" "$@")" || rc=$?
  [ -z "${out}" ] || printf '%s\n' "${out}"
  id=""; [ "${rc}" -ne 0 ] || id="$(python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d.get("identifier") or d.get("custom_id") or d["id"])' <<< "${out}" 2>/dev/null)"
  [ -z "${id}" ] || echo "▶ Próximo: /engineer:start ${id}" >&2
  case "${rc}" in 0|4) notify_changed ;; esac   # no 4 o card novo existe: só o trocado não fechou
  exit "${rc}"
fi

# Done não pula o ciclo da casa (SAC-1733): card com ciclo aberto só fecha pelo `engineer-cycle.sh advance <CARD> done`. Mora
# aqui para valer em todo provider com executável; quem lê o estado do ciclo é o próprio engineer-cycle.sh (done-guard).
# Passam direto os nomes de estado intermediário e de cancelamento da lista abaixo (os do linear, do kg e os sinônimos do
# clickup). Qualquer outro (Done, completed, stateId, nome próprio da casa) pergunta pelo ciclo: variante nova recusa, não escapa.
# TM_CYCLE_ADVANCE=<CARD> é o sinal do advance. É conveniência, não fronteira de segurança: quem o exportar à mão passa.
# O ciclo que não vai ser cumprido se encerra com `engineer-cycle.sh close <CARD> --reason "<motivo>"`, e aí o Done passa.
# Limites: vale o ciclo do repo da pasta atual; com ciclo aberto, estado intermediário fora da lista também recusa; o UUID do linear e o outro id do clickup (nativo
# ou custom) não se ligam ao ciclo aberto sob o id legível, porque isso pediria rede; o adapter chamado direto não passa aqui.
cycle_gate() {  # <args do status.transition>
  local cycle="${HERE}/../../validation/engineer-cycle.sh" out rc=0 calm=0 known=0 a
  local -a pos=() same=()
  [ -f "${cycle}" ] || return 0
  while [ $# -gt 0 ]; do   # a leitura do kg.py: --opção leva o valor seguinte, e depois de «--» tudo é posicional
    case "$1" in
      --) shift; pos+=("$@"); break ;;
      --*) shift; [ $# -eq 0 ] || shift ;;
      *) pos+=("$1"); shift ;;
    esac
  done
  [ "${#pos[@]}" -ge 2 ] || return 0   # falta argumento: o adapter diz o uso
  [ "${TM_CYCLE_ADVANCE:-}" != "${pos[0]}" ] || return 0
  shopt -s nocasematch
  case "${pos[1]}" in
    triage|backlog|bakclog|ideas|icebox|refinement|in[-_\ ]refinement|todo|to[-_\ ]do|open|pending|unstarted|not[-_\ ]started) calm=1 ;;
    started|doing|wip|in[-_\ ]progress|review|reviewing|in[-_\ ]review|code[-_\ ]review|pull[-_\ ]request|qa|testing) calm=1 ;;
    canceled|cancelled|duplicate|wont[-_\ ]do|won\'t[-_\ ]do) calm=1 ;;
    done|complete|completed|closed|resolved|archived) known=1 ;;
  esac
  shopt -u nocasematch
  [ "${calm}" -eq 0 ] || return 0
  if [ "${provider}" = "linear" ] && [ -f "${HERE}/quota-fallback.py" ]; then   # o card que nasceu local tem dois ids
    out="$(python3 -I -B "${HERE}/quota-fallback.py" "${provider}" "${exe}" "${HERE}/adapters/${provider}.${exe}" local.aliases "${pos[0]}")" || {
      echo "tm: não medido: não sei se ${pos[0]} tem outro id com ciclo aberto (motivo acima). O card não mudou; cure o motivo e repita." >&2; exit 2; }
    while IFS= read -r a; do [ -z "${a}" ] || same+=("${a}"); done <<< "${out}"
  fi
  bash "${cycle}" done-guard "${pos[0]}" ${same[@]+"${same[@]}"} >&2 || rc=$?
  [ "${rc}" -ne 0 ] || return 0
  [ "${rc}" -ne 1 ] || [ "${known}" -eq 1 ] || echo "tm: «${pos[1]}» não está entre os estados intermediários que conheço; se for um, use o nome canônico: In Progress ou In Review" >&2
  exit "${rc}"   # 1 ciclo aberto · 2 não medido
}
[ "$1" != "status.transition" ] || cycle_gate "${@:2}"

# Todo card tem nó (SAC-1244): a subtarefa nasce com nó, e a troca de estado chega ao nó do card. O item.create faz o
# mesmo por dentro do portão acima. Contrato no cabeçalho do card-node.py. A troca de estado também declara ou tira o card
# que a sessão está fazendo (SAC-1692); o registro e a declaração à mão são do work_now.py.
# «A depende de B» se grava por `link.create A B --type blocked_by`: a relação no provider e a aresta DEPENDS_ON no nó de A; o
# item.read completo devolve os dois sentidos em `dependencies` (linear e kg).
if [ "$1" = "hierarchy.subtask_create" ] || [ "$1" = "status.transition" ] || [ "$1" = "link.create" ]; then
  command -v python3 >/dev/null 2>&1 || { echo "tm: python3 ausente — o nó do card exige python3" >&2; exit 2; }
  run_verb "$1" python3 -I -B "${HERE}/card-node.py" run "${provider}" "${exe}" "${HERE}/adapters/${provider}.${exe}" "$@"
fi

fallback="${HERE}/quota-fallback.py"
if [ "$1" = "sync" ] && [ "${provider}" != "linear" ]; then
  echo "tm: sync só se aplica ao provider com queda local por cota (hoje: linear); o ativo é '${provider}'" >&2; exit 2
fi
if [ "${provider}" = "linear" ] && [ "$1" != "--capabilities" ] && [ -f "${fallback}" ]; then
  command -v python3 >/dev/null 2>&1 || { echo "tm: python3 ausente — o executável do ${provider} exige python3" >&2; exit 2; }
  run_verb "$1" python3 -I -B "${fallback}" "${provider}" "${exe}" "${HERE}/adapters/${provider}.${exe}" "$@"
fi

if [ "${exe}" = "py" ]; then
  command -v python3 >/dev/null 2>&1 || { echo "tm: python3 ausente — o executável do ${provider} exige python3" >&2; exit 2; }
  run_verb "$1" python3 -I -B "${HERE}/adapters/${provider}.py" "$@"
else
  run_verb "$1" bash "${HERE}/adapters/${provider}.sh" "$@"
fi
