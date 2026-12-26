#!/usr/bin/env bash
# =============================================================================
# Onion — pre-merge-commit hook NATIVO (roda o gate do pre-commit irmão)
# -----------------------------------------------------------------------------
# Um `git merge` SEM conflito grava o commit chamando o pre-merge-commit, e NÃO o pre-commit
# (githooks(5)): sem este hook o gate do Onion não roda nesse caminho, e só o merge COM conflito
# (que termina num `git commit`) passava por ele. Sinal do hub de 2026-12-08, card SAC-1023.
# githooks(5), git 2.43: sem parâmetros; roda depois do merge feito e antes da mensagem; saída
# não-zero aborta o merge antes do commit; `--no-verify` o pula; o default dele chama o pre-commit.
# Este hook faz o mesmo que o default, de forma explícita e versionada: roda o pre-commit IRMÃO
# (mesmo diretório), com os mesmos argumentos e stdin. O índice já tem o resultado do merge, então
# o gate vê o diff staged contra o 1º pai, como no merge com conflito.
# O core e o adotante usam o MESMO conteúdo: o `.githooks/pre-merge-commit` do core é cópia deste
# template (a bancada `githook` confere), e o install-onion-githook.sh o provisiona no adotante.
# =============================================================================
# >>> onion-hook-trampoline >>>
# TRAMPOLIM DE WORKTREE: com core.hooksPath ABSOLUTO (o Claude Code o grava ao criar worktree de
# agente), toda worktree rodaria o hook do checkout PRINCIPAL e um PR que muda este hook não seria
# provado por ele mesmo. Só age quando ESTE hook mora no `.githooks/` do checkout principal deste
# repo (identidade de diretório; hook em `.git/hooks`, husky ou diretório central não trampolina).
# Aí, se a árvore atual tem o MESMO hook, executável e de conteúdo diferente, ele assume com os
# mesmos argumentos e stdin. Árvore sem o hook: segue este (o gate nunca deixa de rodar). Hook da
# árvore presente e NÃO executável: FALHA FECHADO (revisão do adotante sge, 2026-10-26). Antes caía em
# silêncio no do principal: o hook sob teste não rodava, e o bit perdido chegava à main, onde o git
# IGNORA hook não executável e o gate inteiro some. Rodá-lo por `bash` esconderia o mesmo bit perdido.
# ⚠️ LIMITE DO GIT, declarado (revisão adversarial do adotante sge, 2026-10-27): a falha fechada só existe
# com o hooksPath ABSOLUTO, porque é só aí que ESTE arquivo roda numa worktree. Com o RELATIVO (o
# `.githooks` da ativação) o git resolve o hook DENTRO da worktree, acha-o não executável, o IGNORA (só
# um `hint:`) e o commit sai rc 0 sem este bloco nem o gate rodarem; nenhum código de hook alcança esse
# caso. Quem o pega por outro caminho é a prova do gate (`prove-gate-blocks.sh`, rc 3 "não é executável
# (o git o ignora)") e o `chmod +x` da instalação. O bit perdido COMMITADO (modo 100644) segue sem guarda
# no commit do relativo; confira com `git ls-files -s .githooks/pre-commit` (tem de dizer 100755).
# A variável guarda o alvo contra laço e é limpa logo abaixo, para não vazar a um git aninhado.
_onion_top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
_onion_cmn="$(CDPATH= cd "$(git rev-parse --git-common-dir 2>/dev/null || echo /nonexistent)" 2>/dev/null && cd .. && pwd || true)"
_onion_tt="${_onion_top}/.githooks/${0##*/}"
if [ -n "${_onion_top}" ] && [ -n "${_onion_cmn}" ] && [ "${0%/*}" -ef "${_onion_cmn}/.githooks" ] \
   && [ "${ONION_HOOK_TRAMPOLINED:-}" != "${_onion_tt}" ] && [ -f "${_onion_tt}" ] && ! [ "${_onion_tt}" -ef "$0" ]; then
  if ! [ -x "${_onion_tt}" ]; then
    echo "❌ ${0##*/} bloqueado: ${_onion_tt} existe e NÃO é executável — o git o ignoraria e o gate desta árvore não roda. Corrija: chmod +x '${_onion_tt}' (e commite o modo 100755)." >&2
    exit 1
  fi
  if ! cmp -s "${_onion_tt}" "$0"; then
    export ONION_HOOK_TRAMPOLINED="${_onion_tt}"
    exec "${_onion_tt}" "$@"
  fi
fi
unset _onion_top _onion_cmn _onion_tt ONION_HOOK_TRAMPOLINED
# <<< onion-hook-trampoline <<<
_onion_pc="${0%/*}/pre-commit"
# sem pre-commit irmão não há gate a rodar (o default do git faz o mesmo)
[ -e "${_onion_pc}" ] || exit 0
# pre-commit presente e NÃO executável: o git o ignoraria em silêncio; aqui o merge FALHA FECHADO
if ! [ -x "${_onion_pc}" ]; then
  echo "Onion: ${_onion_pc} não é executável: o merge não passaria pelo gate (chmod +x e commite o modo 100755)." >&2
  exit 1
fi
# O `git merge` grava a árvore que calculou ANTES de chamar este hook e não relê o índice: o que o gate
# corrigir sozinho (projeção regenerada, recarimbo do resíduo, `git add` de formatador) ficaria FORA do
# commit de merge, e o gate teria aprovado uma árvore que não é a gravada (refutador do gate do merge sem conflito, SAC-1023). Então
# compara a árvore do índice antes e depois: se o gate a mudou, o merge para aqui, com o MERGE_HEAD, e o
# `git commit` seguinte grava com as correções (e passa de novo pelo pre-commit).
# write-tree que falha (índice ilegível) deixaria a comparação muda: falha FECHADO, nunca pula a checagem calado.
_onion_t0="$(git write-tree 2>/dev/null)" || { echo "Onion: git write-tree falhou antes do gate: o merge não segue sem a checagem do índice." >&2; exit 1; }
# No pre-merge-commit o git ainda NÃO gravou o MERGE_HEAD (medido): o pre-commit sabe que é merge por esta variável
# e, por ONION_PRE_MERGE_OWNER, quem é o git deste merge: o vigia de órfão (orphan-watch.sh) o confere, onde o pre-commit o liga (KG-232)
ONION_PRE_MERGE_COMMIT=1 ONION_PRE_MERGE_OWNER="$$:${PPID}" "${_onion_pc}" "$@" || exit $?
_onion_t1="$(git write-tree 2>/dev/null)" || _onion_t1=""
if [ "${_onion_t0}" != "${_onion_t1}" ]; then
  echo "Onion: o gate corrigiu o índice durante o merge (o git gravaria a árvore de antes). Confira com 'git status' e conclua com 'git commit'." >&2
  exit 1
fi
exit 0
