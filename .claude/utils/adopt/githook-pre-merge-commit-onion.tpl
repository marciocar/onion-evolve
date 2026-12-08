#!/usr/bin/env bash
# =============================================================================
# Onion — pre-merge-commit hook NATIVO (roda o gate do pre-commit irmão)
# -----------------------------------------------------------------------------
# Um `git merge` SEM conflito grava o commit chamando o pre-merge-commit, e NÃO o pre-commit
# (githooks(5)): sem este hook o gate do Onion não roda nesse caminho, e só o merge COM conflito
# (que termina num `git commit`) passava por ele. Sinal do hub de 2026-12-08, card SAC-1023.
# githooks(5), git 2.43: sem parâmetros; roda depois do merge feito e antes da mensagem; saída
# não-zero aborta o merge antes do commit; `--no-verify` o pula; o default dele chama o pre-commit.
# Este hook faz o mesmo que o default, de forma explícita e versionada: exec do pre-commit IRMÃO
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
exec "${_onion_pc}" "$@"
