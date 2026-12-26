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
# LIMITES: mede a LIGAÇÃO, nunca se o gate funciona (isso é o prove-gate-blocks.sh). Outro pre-commit ativo conta como ligado
# quando ele, ou o arquivo do gestor que ele invoca, CITA o gate fora de comentário: é texto, não execução. Gate chamado por
# caminho indireto (script do package.json, por exemplo) sai como «não vi»: na dúvida, avisa.
# `core.hooksPath` errado no config.worktree vence a cura, e o aviso continua até alguém corrigi-lo ali; raiz com quebra de linha no
# nome não é medida. Git mais lento que o teto (disco de rede, máquina carregada) sai como «não medi».
root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"

githook_notice() (  # subshell: o unset e o exit não saem daqui
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX
  # são 2 chamadas de git: com os 4 s da varredura abaixo, o pior caso cabe nos 5 s do hook
  lim=(); command -v timeout >/dev/null 2>&1 && lim=(timeout 0.4)
  gate='lint-artifacts\.sh|\.githooks/pre-commit'
  cites() { local re="$1"; shift; grep -qsE "^[[:space:]]*([^#[:space:]].*)?(${re})" "$@"; }   # fora de comentário
  not_measured() {
    local d="${root}"   # sem o git, a raiz se acha subindo até o .git; fora de repo e em bare não há, e cala
    while [ -n "${d}" ] && [ ! -e "${d}/.git" ]; do case "${d}" in */*) d="${d%/*}" ;; *) d="" ;; esac; done
    [ -n "${d}" ] && cites 'lint-artifacts\.sh' "${d}/.githooks/pre-commit" \
      && echo "🪝 Não medi se o pre-commit do Onion está ligado neste clone (o git falhou ou demorou): isto não é aprovação."
    exit 0
  }
  # numa chamada só, a raiz e o diretório de hooks que o git usa de fato: honra o core.hooksPath de qualquer escopo, o `~/` e a
  # worktree. O caminho relativo sai relativo a ${root}.
  top="$("${lim[@]}" git -C "${root}" rev-parse --show-toplevel --git-path hooks 2>/dev/null)" || not_measured
  hooks="${top#*$'\n'}"; top="${top%%$'\n'*}"
  onion="${top}/.githooks/pre-commit"
  cites 'lint-artifacts\.sh' "${onion}" || exit 0
  case "${hooks}" in /*) ;; *) hooks="${root}/${hooks}" ;; esac
  active="${hooks}/pre-commit"
  if [ -f "${active}" ] && [ -x "${active}" ]; then
    # o próprio .githooks/pre-commit cita o lint; no husky v9 (`.husky/_`) o hook de verdade é o irmão de cima
    real="${hooks%/_}/pre-commit"
    cites "${gate}" "${active}" "${real}" && exit 0
    # a config do gestor só vale se o hook ativo invoca aquele gestor
    cites lefthook "${active}" && cites "${gate}" "${top}"/{,.}lefthook.* && exit 0
    cites pre_commit "${active}" && cites "${gate}" "${top}/.pre-commit-config.yaml" && exit 0
    msg="Neste clone o git roda outro pre-commit (${real}), e não vi nele a chamada do pre-commit do Onion (.githooks/pre-commit). Chamar o gate no início daquele hook, parando se ele falhar, é decisão de quem o mantém: avise a pessoa, não mude sozinho"
  else
    fix_mode='chmod +x "$(git rev-parse --show-toplevel)/.githooks/pre-commit"'   # vale colado em qualquer pasta do repo
    if [ "${active}" -ef "${onion}" ]; then cure="${fix_mode}"
    elif cites "${gate}" "${top}/.husky/pre-commit"; then cure="instale as dependências do projeto (o husky as usa para ligar o .husky/pre-commit, que chama o gate)"
    else
      cure="git config core.hooksPath .githooks"
      [ -x "${onion}" ] || cure="${fix_mode} && ${cure}"
      others=0
      for f in "${top}/.husky" "${top}"/{,.}lefthook.* "${top}/.pre-commit-config.yaml"; do [ -e "${f}" ] && others=1; done
      for f in "${hooks}"/*; do case "${f}" in *.sample) ;; *) [ -f "${f}" ] && [ -x "${f}" ] && others=1 ;; esac; done
      [ "${others}" -eq 0 ] || cure="${cure} (atenção: o git passa a usar só os hooks de .githooks/, e este projeto tem outros hooks ou um gestor de hooks)"
    fi
    msg="O pre-commit do Onion (.githooks/pre-commit) não está ligado neste clone: o git não o roda nos commits. Para ligar: ${cure}. Ligar é ato de quem usa: avise a pessoa, não ligue sozinho"
  fi
  # só o rastreado viaja no clone: rc 1 é cópia solta de adoção em curso, e cala; outro rc é falha da medida
  "${lim[@]}" git -C "${top}" ls-files --error-unmatch .githooks/pre-commit >/dev/null 2>&1; rc=$?
  case "${rc}" in 0) ;; 1) exit 0 ;; *) not_measured ;; esac
  echo "🪝 ${msg}. (Medi só a ligação, não o gate.)"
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
