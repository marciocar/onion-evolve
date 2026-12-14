#!/usr/bin/env bash
# =============================================================================
# applied-delta.sh — "Arquivos aplicados" do relatório do --update, MEDIDO NO ALVO
#
# POR QUE EXISTE (sinal de campo de um hub, 2026-10-19, fricção 3): o relatório colava
# `git diff --stat <pin>..HEAD -- <manifesto>` da FONTE e dizia 239 arquivos; no alvo chegaram 540. A
# diferença era `vendor/kg-ssot` (389 arquivos), que já existia no core no pin mas só ENTROU NO MANIFESTO
# depois dele (5eed13fa, 2026-10-15): para o alvo ele chega inteiro, e o delta da fonte só conta o que mudou
# desde o pin. Toda entrada nova do manifesto cai nesse buraco. O delta da fonte responde "o que mudou no
# core"; a pergunta do relatório é "o que chegou no alvo", e só o alvo responde.
#
# COMO MEDE: no repo do alvo (a branch dedicada do update, ou a worktree irmã), de merge-base(<integração>,
# HEAD) até HEAD — o merge da onion/vendor e o que mais estiver commitado na branch — e, à parte, o que
# ainda está na árvore sem commit (config pós-merge, carimbo), que o commit durável leva em seguida. O
# merge-base, e não a ponta da integração, para que um commit novo na integração não entre na conta. E o
# merge-base mais novo entre o nome dado, o upstream dele e origin/<nome> (a ref local pode estar atrás).
#
# USO  : applied-delta.sh <WORK> <INTEGRATION_BRANCH>
# SAÍDA: `Arquivos aplicados (medido no alvo): N commitados + M pendentes`, a quebra por diretório
#        (2 níveis) e o `git diff --stat` do intervalo
# EXIT : 0 = medido · 3 = não pude medir (não é repo git, integração inexistente, sem merge-base) —
#        escreva NÃO MEDIDO no relatório, nunca o delta da fonte no lugar
# =============================================================================
set -uo pipefail
W="${1:?uso: applied-delta.sh <WORK> <INTEGRATION_BRANCH>}"
INT="${2:?uso: applied-delta.sh <WORK> <INTEGRATION_BRANCH>}"

nm() { echo "ARQUIVOS APLICADOS NÃO MEDIDOS: $*" >&2; exit 3; }
git -C "${W}" rev-parse --git-dir >/dev/null 2>&1 || nm "${W} não é um repo git."
git -C "${W}" rev-parse --verify --quiet "${INT}^{commit}" >/dev/null || nm "a integração '${INT}' não existe em ${W}."
base="$(git -C "${W}" merge-base "${INT}" HEAD 2>/dev/null)" || nm "sem merge-base entre '${INT}' e HEAD em ${W}."
[ -n "${base}" ] || nm "sem merge-base entre '${INT}' e HEAD em ${W}."
# ⚠️ A REF LOCAL DA INTEGRAÇÃO PODE ESTAR ATRÁS DA REMOTA — sinal de campo de um adotante, 2026-11-05. O
# adopt.md passa o NOME (`develop`), a ref local estava 2 commits atrás de `origin/develop`, e a branch do
# update tinha esses 2 commits: o merge-base caía 2 commits antes, e 31 arquivos de PRODUTO (apps/, scripts/)
# entravam como "aplicados" (1.403 → 1.434). A cura mora aqui e não só no chamador: medir pela ref que o
# chamador lembrou de buscar é medir pela memória dele. Candidatas: o nome dado, o upstream dele e
# `origin/<nome>`; vale o merge-base MAIS NOVO (o que descende dos outros), que é o último ponto da
# integração que HEAD já contém — vale para local atrás E para local à frente da remota.
REF="${INT}"
_cands=("${INT}")
_up="$(git -C "${W}" rev-parse --abbrev-ref --symbolic-full-name "${INT}@{upstream}" 2>/dev/null)" && _cands+=("${_up}")
git -C "${W}" rev-parse --verify --quiet "refs/remotes/origin/${INT}^{commit}" >/dev/null && _cands+=("origin/${INT}")
for _c in "${_cands[@]}"; do
  _b="$(git -C "${W}" merge-base "${_c}" HEAD 2>/dev/null)" || continue
  [ -n "${_b}" ] || continue
  if [ "${_b}" != "${base}" ] && git -C "${W}" merge-base --is-ancestor "${base}" "${_b}" 2>/dev/null; then
    base="${_b}"; REF="${_c}"
  fi
done

# -c core.quotepath=off: nome com acento sai como está, e a contagem por linha não muda com isso.
# Merge do framework PENDENTE (o --update, SAC-1023): o delta mora no ÍNDICE até o commit durável; mede-se
# merge-base..índice, senão o framework inteiro sairia como «pendente» sem a quebra por diretório.
_to=(HEAD); _lbl="HEAD"; _cnt="commitados"
if git -C "${W}" rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1; then _to=(--cached); _lbl="índice, merge PENDENTE"; _cnt="no merge pendente"; fi
if [ "${_to[0]}" = HEAD ]; then
  names="$(git -C "${W}" -c core.quotepath=off diff --no-renames --name-only "${base}" HEAD)" || nm "git diff falhou em ${W}."
else
  names="$(git -C "${W}" -c core.quotepath=off diff --no-renames --name-only --cached "${base}")" || nm "git diff falhou em ${W}."
fi
n=0; [ -n "${names}" ] && n="$(printf '%s\n' "${names}" | wc -l)"
if [ "${_to[0]}" = HEAD ]; then
  pend="$(git -C "${W}" -c core.quotepath=off status --porcelain --untracked-files=all)" || nm "git status falhou em ${W}."
else
  # com o merge pendente, pendente é o que tem mudança FORA do índice (2ª coluna do porcelain ≠ espaço: MM, AM, UD,
  # DD, ??…); o só-staged já conta acima. Falha do status é NÃO MEDIDO, nunca «0 pendentes».
  _st="$(git -C "${W}" -c core.quotepath=off status --porcelain --untracked-files=all)" || nm "git status falhou em ${W}."
  pend="$(grep '^.[^ ]' <<< "${_st}" || true)"
fi
m=0; [ -n "${pend}" ] && m="$(printf '%s\n' "${pend}" | wc -l)"

echo "Arquivos aplicados (medido no alvo, merge-base(${REF})..${_lbl}): ${n} ${_cnt} + ${m} pendentes"
if [ "${n}" -gt 0 ]; then
  echo "Por diretório:"
  printf '%s\n' "${names}" | awk -F/ '{ k = (NF > 2) ? $1 "/" $2 : (NF == 2 ? $1 : "(raiz)"); c[k]++ }
    END { for (k in c) printf "  %6d  %s\n", c[k], k }' | LC_ALL=C sort -k1,1nr -k2,2
  echo
  if [ "${_to[0]}" = HEAD ]; then git -C "${W}" -c core.quotepath=off diff --no-renames --stat=200 "${base}" HEAD | tail -n 1
  else git -C "${W}" -c core.quotepath=off diff --no-renames --stat=200 --cached "${base}" | tail -n 1; fi
fi
exit 0
