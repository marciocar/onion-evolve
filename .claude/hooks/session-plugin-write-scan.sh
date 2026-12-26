#!/usr/bin/env bash
# SessionStart (Onion) — lista os arquivos com FORMA de plugin (`<nome>/.claude-plugin/` e `<nome>/hooks/`, no 1º nível de cada skill)
# em .claude/skills e na pasta de skills do usuário. Só avisa: o SessionStart não barra nada, e a pasta de casa nunca barra. FORMA não é CARGA: as células medidas em 2026-11-04 mostram que pasta aninhada (S3) e projeto sem
# aceite de confiança (S2) não carregam, e que a pasta de skills do usuário carrega mesmo sem aceite (S5). Por isso o aviso não
# afirma que carregou e não manda desconfiar de tudo: ele dá os caminhos e diz o que o maestro confere. Silencioso quando limpo;
# nunca falha a sessão (exit 0 sempre). Lógica e teto em plugin-write-scan-check.sh; o veto é o pretooluse-plugin-write-guard.sh.
#
# E, antes da varredura, UMA linha quando o pre-commit do Onion está no repo e o git não o roda (SAC-1547, medido em 2026-12-21):
# `core.hooksPath` é config local e não viaja no clone, então o clone novo nasce com o gate desligado e ninguém percebe. Só lê;
# ligar é ato de quem usa. Mora aqui por ser outra conferência de partida que cala quando está limpa.
# LIMITES: mede a LIGAÇÃO, nunca se o gate funciona (isso é o prove-gate-blocks.sh). O gestor de hooks (husky, lefthook,
# pre-commit, script do package.json) conta como ligado quando algum arquivo dele CITA o gate fora de comentário: é texto, não execução.
root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"

githook_notice() (  # subshell: o unset e o exit não saem daqui
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX
  lim=(); command -v timeout >/dev/null 2>&1 && lim=(timeout 1)
  is_onion() { [ -f "$1" ] && grep -qsE '^[[:space:]]*[^#[:space:]].*lint-artifacts\.sh' "$1"; }
  calls_gate() { grep -qsE '^[[:space:]]*([^#[:space:]].*)?(lint-artifacts\.sh|\.githooks/pre-commit)' "$@"; }
  not_measured() {
    [ -e "${root}/.git" ] && is_onion "${root}/.githooks/pre-commit" \
      && echo "🪝 Não medi se o pre-commit do Onion está ligado neste clone (o git falhou ou demorou): isto não é aprovação."
    exit 0
  }
  # numa chamada só, a raiz e o diretório de hooks que o git usa de fato: honra o core.hooksPath de qualquer escopo, o `~/` e a
  # worktree. O caminho relativo sai relativo a ${root}. Bare e fora de repo caem no not_measured, que ali cala.
  top="$("${lim[@]}" git -C "${root}" rev-parse --show-toplevel --git-path hooks 2>/dev/null)" || not_measured
  hooks="${top#*$'\n'}"; top="${top%%$'\n'*}"
  onion="${top}/.githooks/pre-commit"
  is_onion "${onion}" || exit 0
  case "${hooks}" in /*) ;; *) hooks="${root}/${hooks}" ;; esac
  active="${hooks}/pre-commit"
  tail_txt="Ligar é ato de quem usa: avise a pessoa, não ligue sozinho. (Medi só a ligação, não o gate.)"
  if [ -f "${active}" ] && [ -x "${active}" ]; then
    # vale para o próprio .githooks/pre-commit (que cita o lint) e para quem o chama; o husky v9 aponta para `.husky/_`, e o hook de verdade é o irmão de cima
    calls_gate "${active}" "${hooks%/_}/pre-commit" "${top}"/{,.}lefthook.{yml,yaml,toml,json} \
      "${top}/.pre-commit-config.yaml" "${top}/package.json" && exit 0
    where="a ele (o diretório: git rev-parse --git-path hooks)"
    [ "${hooks}" -ef "${top}/.husky/_" ] && where="ao .husky/pre-commit"
    msg="O git roda outro pre-commit neste clone, e não achei nele a chamada do pre-commit do Onion (.githooks/pre-commit). Para encadear, acrescente ${where} a linha: bash .githooks/pre-commit"
  else
    if [ "${active}" -ef "${onion}" ]; then cure="chmod +x .githooks/pre-commit"
    elif calls_gate "${top}/.husky/pre-commit"; then cure="instale as dependências do projeto (o husky as usa para ligar o .husky/pre-commit, que chama o gate)"
    else
      cure="git config core.hooksPath .githooks"
      [ -x "${onion}" ] || cure="chmod +x .githooks/pre-commit && ${cure}"
      others=0; [ -d "${top}/.husky" ] && others=1
      for f in "${hooks}"/*; do case "${f}" in *.sample) ;; *) [ -f "${f}" ] && [ -x "${f}" ] && others=1 ;; esac; done
      [ "${others}" -eq 0 ] || cure="${cure} (atenção: o git passa a usar só os hooks de .githooks/, e este clone tem outros)"
    fi
    msg="O pre-commit do Onion (.githooks/pre-commit) não está ligado neste clone: o git não o roda nos commits. Para ligar: ${cure}"
  fi
  # só o rastreado viaja no clone; cópia solta de adoção em curso não é este defeito
  "${lim[@]}" git -C "${top}" ls-files --error-unmatch .githooks/pre-commit >/dev/null 2>&1 || exit 0
  echo "🪝 ${msg}. ${tail_txt}"
)
githook_notice || true

check="${root}/.claude/validation/plugin-write-scan-check.sh"
[ -f "${check}" ] || exit 0
out="$(ONION_PW_SCAN_TIMEOUT=3 timeout 4 bash "${check}" "${root}" --home --format tsv 2>/dev/null)"; rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "🧩 A varredura de plugin em .claude/skills NÃO RODOU (rc=${rc}): isto não é aprovação."
  exit 0
fi
[ -n "${out}" ] || exit 0
n="$(printf '%s\n' "${out}" | wc -l | tr -d '[:space:]')"
echo "🧩 ${n} arquivo(s) com FORMA de plugin em .claude/skills. Forma não é carga: pode ter carregado nesta sessão, ou não. O maestro confere estes caminhos: quem escreveu cada um, e se há hooks/hooks.json com módulo. Plugin se instala pelo mecanismo próprio do Claude Code (/plugin, marketplace ou --plugin-dir), não escrevendo em skills: o que não for do maestro sai, fora da sessão ou por rm."
# o caminho já vem saneado pela varredura: um por linha, só imprimíveis
printf '%s\n' "${out}" | cut -f3 | head -n 20 | sed 's/^/  - /'
exit 0
