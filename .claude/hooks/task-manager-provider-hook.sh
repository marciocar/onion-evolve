#!/usr/bin/env bash
# =============================================================================
# task-manager-provider-hook.sh — SessionStart: anuncia o TASK_MANAGER_PROVIDER ativo.
#
# Propósito : O hook antigo (inline no settings.json) lia SÓ o ARQUIVO .env; o adapter
#             (detector.md) lê o AMBIENTE (process.env). Fontes diferentes → as duas
#             podiam divergir. Sinal de campo (adoção legacy 2026-07, D2): o projeto
#             usa direnv+pass (SEM .env solto), o Linear está provado e2e, e mesmo assim
#             o hook anunciava 'none' a cada boot. Pior caso simétrico: .env declara um
#             provider que o ambiente não tem → o hook anunciava um ✅ cosmético que o
#             adapter (cego) não honra. [[fix-must-become-mechanism]]
#
# Correção  : consulta o AMBIENTE PRIMEIRO (mesma fonte do adapter → hook e adapter
#             concordam), com .env como FALLBACK HONESTO — quando o provider só existe
#             no .env (não carregado no ambiente), avisa que o adapter ficaria cego em
#             vez de anunciar um provider cosmético.
#
# Saída     : JSON de hookSpecificOutput (additionalContext) no STDOUT. Nunca falha o
#             boot (set -uo pipefail + defaults). Determinístico, sem LLM.
#
# Consumido por .claude/settings.json (SessionStart) e exercitado pelo lint-selftest.sh
# (run_task_manager_hook_selftests).
# =============================================================================
set -uo pipefail

# o texto pode levar um caminho: sem escapar, `"` e `\` geram JSON inválido
emit() {
  local s="$1"
  s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\n'/\\n}"; s="${s//$'\t'/\\t}"
  printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"%s"}}\n' "${s}"
}

# (1) AMBIENTE primeiro — é o que o adapter (process.env) enxerga. Hook e adapter alinhados.
p="${TASK_MANAGER_PROVIDER:-}"
if [ -n "${p}" ]; then
  emit "Onion: TASK_MANAGER_PROVIDER ativo = ${p}"
  exit 0
fi

# (2) FALLBACK .env — declarado no arquivo mas AUSENTE do ambiente: o adapter ficaria cego.
#     Avisa honesto (não anuncia provider cosmético). Caminho relativo à raiz do projeto.
ENV_FILE="${CLAUDE_PROJECT_DIR:-.}/.env"
ENV_HINT=".env"
# WORKTREE sem .env: o provider vem do checkout principal, como no tm.sh; sem isto o hook anunciava `none` (2026-11-09).
if [ ! -e "${ENV_FILE}" ]; then
  _common="$(git -C "${CLAUDE_PROJECT_DIR:-.}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [ -n "${_common}" ] && [ -e "$(dirname "${_common}")/.env" ]; then ENV_FILE="$(dirname "${_common}")/.env"; ENV_HINT="$(printf '%q' "${ENV_FILE}")"; fi
fi
# ILEGÍVEL não é "none": abertura de verdade, porque sob sandbox `[ -r ]` responde legível. Só arquivo regular: FIFO penduraria.
if [ -e "${ENV_FILE}" ] && ! { [ -f "${ENV_FILE}" ] && { : < "${ENV_FILE}"; } 2>/dev/null; }; then
  emit "Onion: o .env existe mas esta ilegivel (sandbox ou permissao): provider desconhecido, o adapter fica cego"
  exit 0
fi
if [ -f "${ENV_FILE}" ]; then
  # UM parser só: o do env-check.sh, quando presente (o Elenxo mediu que dois parsers "alinhados" divergiam em aspas e
  # comentário). Sem o helper, o awk abaixo; e um valor fora da lista de providers não é ecoado.
  HELPER="${CLAUDE_PROJECT_DIR:-.}/.claude/utils/task-manager/env-check.sh"
  if [ -f "${HELPER}" ]; then
    pf="$(TASK_MANAGER_PROVIDER= bash "${HELPER}" --env "${ENV_FILE}" --provider 2>/dev/null)"
    [ "${pf}" = ausente ] && pf=""
  else
  pf="$(awk '{ l=$0; sub(/^[ \t]*export[ \t]+/, "", l) } l ~ /^[ \t]*TASK_MANAGER_PROVIDER[ \t]*=/ { v=l; sub(/^[^=]*=[ \t]*/, "", v); sub(/[ \t]+#.*$/, "", v); sub(/[ \t]+$/, "", v); gsub(/^["\047]|["\047]$/, "", v); sub(/[ \t]+$/, "", v); last=v } END { printf "%s", last }' "${ENV_FILE}" 2>/dev/null)"
    case "${pf}" in jira|clickup|asana|linear|zoho|kg|none|"") ;; *) pf=invalido ;; esac
  fi
  if [ -n "${pf}" ]; then
    # SAC-1190: o aviso aponta o caminho que le o .env COMO DADO. Recomendar o source fazia o agente obediente executar o arquivo.
    # So o provider com executavel (adapters/<p>.py|.sh) e servido pelo tm.sh; os outros leem o AMBIENTE (o adapter em prosa),
    # e o aviso diz isso em vez de prometer o que o tm.sh nao faz (achado do pre-pr).
    # none e invalido saem ANTES da checagem de executavel: o tm.sh sai com rc 2 nos dois («modo offline» e «invalido»),
    # e o conselho de credencial seria falso (refutador do SAC-1190). O valor cru nunca chega aqui (os dois parsers o trocam por invalido antes), e o aviso tambem nao o ecoa: pode ter $(...).
    case "${pf}" in
      none)
        emit "Onion: TASK_MANAGER_PROVIDER=none declarado no .env — modo offline (@task-specialist decompoe localmente): nao ha task manager remoto nem credencial a carregar, e nenhuma chamada de API se tenta"
        exit 0 ;;
      jira|clickup|asana|linear|zoho|kg) ;;
      *)
        emit "Onion: TASK_MANAGER_PROVIDER no .env tem valor invalido (fora de jira|clickup|asana|linear|zoho|kg|none) — rode /meta:setup-integration para corrigir; o tm.sh recusa ate la. Nunca carregue o .env por source: isso executa o arquivo"
        exit 0 ;;
    esac
    _adp="${CLAUDE_PROJECT_DIR:-.}/.claude/utils/task-manager/adapters/${pf}"
    if [ -f "${_adp}.py" ] || [ -f "${_adp}.sh" ]; then
      emit "Onion: TASK_MANAGER_PROVIDER=${pf} declarado no .env e fora do ambiente — o tm.sh le o .env como dado sozinho (bash .claude/utils/task-manager/tm.sh <capacidade>); para conferir: bash .claude/utils/task-manager/env-check.sh --env ${ENV_HINT} --provider|--check|--get <CHAVE>. Nunca carregue o .env por source: isso executa o arquivo"
    else
      emit "Onion: TASK_MANAGER_PROVIDER=${pf} declarado no .env e fora do ambiente — o tm.sh ainda nao tem executavel para ${pf}, e o adapter em prosa le o AMBIENTE: entregue as credenciais por direnv, pass ou o mecanismo de secrets do projeto (/meta:setup-integration); para conferir o que o adapter enxerga: bash .claude/utils/task-manager/env-check.sh --env-only --check ${pf} (ou --env-only --test ${pf}), que olha SO o ambiente (o --check comum cai no .env e daria ok com o adapter cego). Nunca carregue o .env por source: isso executa o arquivo"
    fi
    exit 0
  fi
fi

emit "Onion: TASK_MANAGER_PROVIDER ativo = none (nada declarado: modo offline, sem chamada de API; para configurar um provider, /meta:setup-integration)"
