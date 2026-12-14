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
# commit de merge, e o gate teria aprovado uma árvore que não é a gravada (refutador do SAC-1023). Então
# compara a árvore do índice antes e depois: se o gate a mudou, o merge para aqui, com o MERGE_HEAD, e o
# `git commit` seguinte grava com as correções (e passa de novo pelo pre-commit).
_onion_t0="$(git write-tree 2>/dev/null || true)"
"${_onion_pc}" "$@" || exit $?
_onion_t1="$(git write-tree 2>/dev/null || true)"
if [ -n "${_onion_t0}" ] && [ "${_onion_t0}" != "${_onion_t1}" ]; then
  echo "Onion: o gate corrigiu o índice durante o merge (o git gravaria a árvore de antes). Confira com 'git status' e conclua com 'git commit'." >&2
  exit 1
fi
exit 0
