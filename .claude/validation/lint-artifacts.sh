#!/usr/bin/env bash
# =============================================================================
# lint-artifacts.sh — Linter determinístico do Sistema Onion (sem LLM)
#
# Propósito : Validar artefatos em .claude/ contra regras arquiteturais do
#             framework. Não faz chamadas a modelos — usa apenas grep/wc/find.
#
# Uso       : bash .claude/validation/lint-artifacts.sh [--only=<arquivo>] [--fix] [-h|--help]
#             Rodar a partir da raiz do repositório.
#             --only=<arquivo> varre um arquivo só; --fix reescreve as contagens divergentes para a SSOT.
#             Outro argumento sai 2 sem varrer nada (SAC-1328).
#
# Saída     : Linhas "VIOLATION: <arquivo>: <regra>" para cada violação.
#             Exit 1 se houver pelo menos uma violação HARD.
#             Exit 0 se nenhuma violação HARD for encontrada.
#
# Categorias:
#   HARD  — bloqueia CI / impede merge
#   SOFT  — aviso; não bloqueia
#
# Regras implementadas:
#   1. Frontmatter de agente: name:, description:, tools: obrigatórios
#   2. Frontmatter de comando: description: obrigatório (exceto common/ e README)
#   3. Campo model: não pode conter gpt-4 (linhas iniciando com 'model:')
#   4. Ausência de 'mcp_onion-orchestrator' em .claude/ [HARD]
#   5. Limite de linhas: agente >1500 [HARD], comando >800 [HARD]
#      (common/templates e common/prompts ficam isentos do limite de comando)
#   6. Filenames em .claude/ devem ser kebab-case [SOFT]
#      (exceções: README.md, SKILL.md, ESPERANTO.md e templates com underscore
#       em common/templates)
#   7. Nenhum agente pode ter name: contendo 'worker-orchestrator' [HARD]
#   8. Inventário canônico (docs/onion/inventory.md) em sincronia com o
#      filesystem [HARD] — gerado por inventory.sh; drift bloqueia merge
#   9. Contagens no CLAUDE.md em sincronia com a SSOT [HARD]
#  10. SDAAL: sem chamada direta a provider (mcp_<provider>_* / clickup_mcp /
#      $CLICKUP_TASK_ID) em commands/agents fora de adapters e especialistas
#      [HARD] — consumo de task manager é agnóstico e API-first (integrations §9)
#  11. SDAAL: método de taskManager./tm./forge. usado no consumidor deve EXISTIR
#      na interface (ITaskManager/IForge) [HARD] — pega método agnóstico inventado
#      (ex.: getTaskList em vez de searchTasks) que o grep anti-MCP não vê
#  12. Nomes de tool de agente: estilo-Cursor (read_file, run_terminal_cmd, …)
#      [HARD] — não existem no Claude Code, deixam o subagente sem ferramentas;
#      MCP de underscore único (mcp_<Server>_…) [HARD] — formato é mcp__server__tool
#  13. Templates canônicos (commands/common/templates/) dialeto-puro [HARD] —
#      são copiados verbatim ao criar agentes/comandos; token Cursor ou MCP
#      underscore-único aqui re-propaga o bug para toda nova orquestração
#  14. Meta-specs (docs/meta-specs/) sem dialeto Cursor em exemplos de tools:
#      [HARD] — autoridade L0; token Cursor como item de lista YAML ou MCP
#      underscore-único. A lista de PROIBIÇÃO em prosa/blockquote é isenta
#  15. Frescor de contexto de domínio [SOFT] — arquivo POPULADO em docs/*-context/
#      (exclui README/index) deve carregar carimbo 'Última Atualização'/'updated:';
#      habilita a fase Manage (/meta:context-freshness). No framework = no-op (templates)
#  16. Contagem de inventário-TOTAL divergente da SSOT [SOFT] — comandos/agentes/KBs +
#      categorias; categorias de AGENTE via ONION_AGENT_CATEGORIES (≠ COMMAND_CATEGORIES)
#  17. Frontmatter: valor escalar com ': ' não-aspado [HARD] — quebra YAML no Claude Code
#  18. Documentação versionada sob .claude/docs/ [HARD] — árvore proibida (usar docs/)
#  19. (APOSENTADA na F4 das portas, 2026-10-10) Plugins de vertical sincronizados com as fontes — o
#      `plugins/` saiu do core; o bundle é montado na publicação e julgado lá (plugin-bundle-check.sh)
#  20. Capability Contract: tier de conformance reivindicado é cumprido [HARD] — Bronze (campos
#      mínimos), Silver (requires resolvem), Gold (Silver + loads). Declarar acima do cumprido bloqueia.
#  21. Grafo (docs/onion/graph.md) em sincronia com a spec-as-code [HARD] — gerado por graph.sh;
#      drift (editar à mão OU mudar fonte sem regenerar) bloqueia merge.
#  29. Proveniência INVERTIDA com catraca [HARD+SOFT] — documento de análise sob
#      docs/analysis/ e docs/evolution/research/ deve ser citado em trace:/evidence:
#      por algum .kg.yaml. Passivo no baseline versionado = SOFT; documento NOVO fora
#      do baseline = HARD; baseline que CRESCE = HARD. Delega a kg-provenance-coverage.sh
#      (escopo e exclusões justificados lá). Sinal de um adotante regulado, 2026-07-20.
#
# Convenção: .claude/validation/fixtures/ guarda TEMPLATES de teste das próprias
#   guardas (consumidos por lint-selftest.sh), não artefatos ativos. As 4 regras de
#   varredura ampla (3, 4, 6, 16) isentam '*/validation/fixtures/*'; as demais varrem
#   roots estreitos (agents/, commands/, templates/, meta-specs/, *-context/) que as
#   fixtures não habitam. Por isso uma fixture "bad" não polui o lint real do repo.
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# A MORTE DO LINT NAO PODE PASSAR POR VEREDITO (medido 2026-09-23, na porta publica)
# ---------------------------------------------------------------------------
# O `set -e` acima + um `grep` que LEGITIMAMENTE nao casa mataram este lint DENTRO de uma funcao
# (`check_radar_aufhebung`, baseline vazio): rc=1, ZERO sumario, e o CI leu esse rc=1 como "achou
# violacao HARD". Gate morto disfarcado de julgamento e pior que crash — manda alguem cacar uma
# violacao que nao existe, e o defeito real segue de pe. Foram DUAS hipoteses erradas antes de
# medir, porque a morte era silenciosa: nada na saida dizia que a varredura nao completou.
# O flag prova que o sumario FOI alcancado. Qualquer saida antes dele e `NAO PUDE JULGAR` e sai 2 —
# a mesma convencao dos scripts-irmaos (0 pode julgar · 1 veredito · 2 nao pude).
_LINT_SUMMARY_REACHED=0
_lint_on_exit() {
  local rc="$1"
  trap - EXIT                                     # sem recursao
  if [ -n "${_PAR_DIR:-}" ]; then _par_stop; fi   # nenhum trabalhador sobrevive ao lint (regras em paralelo)
  if [ "${_LINT_SUMMARY_REACHED}" -eq 1 ]; then exit "${rc}"; fi
  if [ "${_LT_ON:-0}" -eq 1 ] && [ -n "${_LT_CUR:-}" ]; then
    echo "ONION_LINT_TIMING: regra em curso ao morrer: ${_LT_CUR} ($(( (${EPOCHREALTIME/[.,]/} - _LT_T0) / 1000000 ))s)" >&2
  fi
  echo ""
  echo "MORREU  O lint terminou ANTES do sumario (rc=${rc}) — NAO PUDE JULGAR (nao e 'zero HARD',"
  echo "        nem veredito). As violacoes acima sao PARCIAIS: a varredura nao completou."
  echo "        Diagnostico: rode \`bash -x\` e leia a ULTIMA linha rastreada. O modo-de-falha"
  echo "        conhecido e \`set -e\` sobre comando que legitimamente nao casa (grep sem"
  echo "        resultado, array vazio) fora de uma guarda \`|| true\`."
  exit 2
}
trap '_lint_on_exit "$?"' EXIT

# ---------------------------------------------------------------------------
# TEMPO POR REGRA (opt-in, SAC-792, 2026-12-05)
# ---------------------------------------------------------------------------
# O lint foi de ~16 s a 440 s sem ninguém ver qual regra cresceu: só havia o tempo total, de fora. Com
# ONION_LINT_TIMING=1, um trap DEBUG cronometra cada chamada `check_*` do nível do script e o sumário imprime
# no STDERR as mais lentas (ONION_LINT_TIMING_TOP, padrão 10), o total e o tempo fora das regras. O STDOUT
# (violações e sumário) não muda: quem lê o veredito não vê diferença.
#   POR QUE TRAP DEBUG: sem `functrace` ele não é herdado por funções nem por subshells, então dispara só nos
#   comandos de TOPO (as ~120 chamadas `check_x` e poucas atribuições): custo desprezível, e as chamadas ficam
#   como estão (o lint-selftest.sh e o rules-registry.sh leem `^check_x$`). A regra fecha no próximo comando de topo.
#   TETO: ONION_LINT_RULE_SOFT_S (padrão 15 s) imprime «AVISO SOFT» por regra acima dele, só no stderr: tempo
#   depende da carga da máquina, e virar violação no stdout tornaria o veredito não determinístico.
#   REGISTRO: ONION_LINT_TIMING_FILE=<caminho> grava o TSV «microssegundos<TAB>regra» de todas as regras.
_LT_ON=0
if [ "${ONION_LINT_TIMING:-0}" = 1 ] && [ -z "${EPOCHREALTIME:-}" ]; then
  echo "ONION_LINT_TIMING: este bash não tem EPOCHREALTIME (exige bash 5) — tempo por regra DESLIGADO, não medido" >&2
elif [ "${ONION_LINT_TIMING:-0}" = 1 ]; then
  _LT_ON=1
  _LT_CUR=""; _LT_T0=0; _LT_ROWS=(); _LT_PARENT_US=0; _LT_JOB_US=""   # _LT_JOB_US: o tempo medido no trabalhador
  _LT_START="${EPOCHREALTIME/[.,]/}"
  # TSV que não se grava AVISA e segue sem ele: sob `set -e` a escrita falha mataria o lint (a medição nunca derruba o veredito)
  if [ -n "${ONION_LINT_TIMING_FILE:-}" ] && ! { : > "${ONION_LINT_TIMING_FILE}"; } 2>/dev/null; then
    echo "ONION_LINT_TIMING: não consigo gravar em ${ONION_LINT_TIMING_FILE}; sigo sem o TSV" >&2
    ONION_LINT_TIMING_FILE=""
  fi
  _lint_timing_tick() {
    local now="${EPOCHREALTIME/[.,]/}"
    if [ -n "${_LT_CUR}" ]; then
      _LT_PARENT_US=$(( _LT_PARENT_US + now - _LT_T0 ))
      # regra que rodou num trabalhador: vale o tempo DELA, não a espera do pai (que segue contada em _LT_PARENT_US)
      _LT_ROWS+=("${_LT_JOB_US:-$(( now - _LT_T0 ))}"$'\t'"${_LT_CUR}"); _LT_JOB_US=""
      # grava ao fechar cada regra: a medida parcial sobrevive a timeout ou morte do lint
      if [ -n "${ONION_LINT_TIMING_FILE:-}" ]; then { printf '%s\n' "${_LT_ROWS[-1]}" >> "${ONION_LINT_TIMING_FILE}"; } 2>/dev/null || true; fi
      _LT_CUR=""
    fi
    case "${BASH_COMMAND}" in
      check_*) _LT_CUR="${BASH_COMMAND%% *}"; _LT_T0="${now}" ;;
    esac
    return 0
  }
  _lint_timing_report() {
    _lint_timing_tick                      # fecha a regra em curso (BASH_COMMAND aqui não é check_)
    local end="${EPOCHREALTIME/[.,]/}" top="${ONION_LINT_TIMING_TOP:-10}" soft="${ONION_LINT_RULE_SOFT_S:-15}"
    [[ "${top}" =~ ^[0-9]+$ ]] || top=10
    [[ "${soft}" =~ ^[0-9]+([.][0-9]+)?$ ]] || soft=15
    [ "${#_LT_ROWS[@]}" -gt 0 ] || { echo "ONION_LINT_TIMING: nenhuma regra medida" >&2; return 0; }
    printf '%s\n' "${_LT_ROWS[@]}" | sort -t$'\t' -k1,1nr | awk -F'\t' -v top="${top}" -v soft="${soft}" \
      -v total="$(( end - _LT_START ))" -v parent="${_LT_PARENT_US}" '
      { n++; sum += $1; if (n <= top) rows[n] = sprintf("  %8.2fs  %s", $1/1e6, $2)
        if ($1/1e6 > soft) warn[++w] = sprintf("AVISO SOFT (teto de %ss, ONION_LINT_RULE_SOFT_S): %s levou %.2fs", soft, $2, $1/1e6) }
      END {
        print "" > "/dev/stderr"
        print "=== Tempo por regra (ONION_LINT_TIMING) — as " (n < top ? n : top) " mais lentas ===" > "/dev/stderr"
        for (i = 1; i <= n && i <= top; i++) print rows[i] > "/dev/stderr"
        printf "  total %.2fs · em regras %.2fs · fora das regras %.2fs · %d regras medidas\n", total/1e6, sum/1e6, (total-parent)/1e6, n > "/dev/stderr"
        for (i = 1; i <= w; i++) print warn[i] > "/dev/stderr"
      }'
    return 0
  }
  trap '_lint_timing_tick' DEBUG
fi

# ---------------------------------------------------------------------------
# Resolução de caminhos: suporte a execução de qualquer diretório
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# O script fica em .claude/validation/; subimos dois níveis para a raiz do repo
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
# a pasta das ferramentas do KG-SSOT, relativa à raiz, para as curas impressas (o resolver único: KG_SSOT_TOOLS →
# vendor/kg-ssot/tools → tools/ do próprio produto; sem ele, o vendor de hoje). Os juízes resolvem a mesma pasta.
. "${SCRIPT_DIR}/../utils/kg/kgssot-tools.sh" 2>/dev/null || kgssot_tools_dir() { return 1; }
KGSSOT_TOOLS_REL="$(kgssot_tools_dir "${REPO_ROOT}")" || KGSSOT_TOOLS_REL="${REPO_ROOT}/vendor/kg-ssot/tools"
KGSSOT_TOOLS_REL="${KGSSOT_TOOLS_REL#"${REPO_ROOT}"/}"
CLAUDE_DIR="${REPO_ROOT}/.claude"

# ── O PREDICADO DE DISPOSITIVO DE CARACTERE, resolvido UMA VEZ (consumido por _find e _count_char_devices) ──
# MEDIDO 2026-11-06 (bwrap reproduzindo o sandbox do Claude Code 2.1.319, GNU findutils 4.9.0): sobre um
# `.claude/loop.md` montado como /dev/null, `find -type c` NÃO casa e `find -type f` CASA — o GNU find julga
# `-type` pelo d_type do readdir, que é o do inode DEBAIXO da montagem (o arquivo vazio que o sandbox criou
# como ponto de montagem). `stat`, `[ -c ]`, `-printf %y` e `-xtype` enxergam o dispositivo. Por isso a forma
# óbvia (`find -type f`) NÃO cura: deixaria o dispositivo passar como regular. `-xtype` é GNU; o find BSD não
# o tem, e lá o `-type` vem do lstat do fts (correto), então cai para `-type c`. Detectado, não presumido.
if find "${CLAUDE_DIR}" -maxdepth 0 -xtype d >/dev/null 2>&1; then
  _CHARDEV_TYPE=(-xtype c)
else
  _CHARDEV_TYPE=(-type c)
fi

# ── PAPEL DO REPO, resolvido UMA VEZ (era três predicados divergentes e um grep por arquivo) ──
# MEDIDO 2026-08-06: o mesmo predicado existia em TRÊS formas neste arquivo — com espaço
# LITERAL (`'^(role: (adopted|hub)|decoupled_from:)'`, 5 usos), tolerante-a-espaço (2 usos) e
# só-folha (2 usos). O write-stamp.sh emite `role: %s` com UM espaço, então a máquina sempre
# casava as três; o rombo é o stamp EDITADO À MÃO. Com `role:adopted` (sem espaço) o repo se
# partia ao meio — metade das guardas via adotante, metade via core — e o dano foi medido em
# sandbox: 7 HARD espúrios. Um predicado, um lugar.
# A âncora de fim (`_ROLE_TAIL`) também mata o casamento por PREFIXO que a forma antiga aceitava:
# `role: adoptedX` deixava de ser confundido com `adopted`. E resolver uma vez, em vez de um
# `grep` dentro do predicado por-arquivo, tira ~1.461 execuções de grep por varredura.
_stamp_has() { grep -qE "$1" "${REPO_ROOT}/.claude/.onion-version" 2>/dev/null; }
_ROLE_TAIL='[[:space:]]*(#.*)?$'
# ⚠️ `standalone` NAO ENTRA AQUI, E A TENTATIVA FOI MEDIDA E REVERTIDA NO MESMO PR (2026-09-18).
# (Isto vale para a PORTA standalone, a que carrega `kind: door`. O ADOTANTE standalone, sem `kind: door`,
# entra no porteiro desde 2026-10-13 pelo bloco logo abaixo do IS_LEAF — a pergunta "sou porta?" é do `kind:`.)
# `IS_DERIVED` nao e "que papel e este" — e um PORTEIRO: dezenove sitios o consomem, dezessete deles
# como `[ "${IS_DERIVED}" -eq 1 ] && return 0`. Acrescentar um papel aqui DESLIGA dezessete guardas
# de uma vez. Medido: a mesma arvore, trocando SO o carimbo `standalone`→`source`, vai de 0 HARD
# para 3 HARD — o verde era comprado por isencao, nao conquistado.
# E o dano concreto que isso abriria, provado pela passada adversarial: com `standalone` derivado, a
# REGRA 80 e a REGRA 81 calam, e uma porta PUBLICA carregando o painel com a biografia do core
# (294 residuos, 1.586 achados que nao sao dela) passaria em 0 HARD. Seria curar a instancia do
# defeito e apagar o DETECTOR DA CLASSE no mesmo commit.
# ONDE `standalone` ENTRA, e por que la e diferente: nos predicados que perguntam "a evidencia
# core-privada esta legitimamente ausente neste papel?" (escada, residuo de revisao, carteiro). La a
# ausencia e de OBJETO e a isencao e correta. Aqui a pergunta e outra — "devo julgar este repo?" —
# e a porta DEVE ser julgada: ela distribui a maquinaria completa.
IS_DERIVED=0; _stamp_has "^([[:space:]]*role:[[:space:]]*(adopted|hub)${_ROLE_TAIL}|[[:space:]]*decoupled_from:)" && IS_DERIVED=1
# ⚠️ A PORTA `source` (2026-10-10, F2 das portas) entra no porteiro, e não é a exceção que o aviso acima
# proíbe: ela SUCEDE a porta onion-core, que hoje se carimba `hub` e já é IS_DERIVED=1. Trocar o carimbo
# para `source` sem isto faria a mesma árvore passar de 0 HARD a 4 (medido: lentes sem objeto viram HARD
# "na fonte", REGRAS 85/92 sem members.yaml) — a porta seria julgada como o core que ela não é. O que
# a distingue do core é `kind: door`, escrito só pelo materializador.
_stamp_has "^[[:space:]]*role:[[:space:]]*source${_ROLE_TAIL}" && _stamp_has '^[[:space:]]*kind:[[:space:]]*door([[:space:]]|$)' && IS_DERIVED=1

# ── O REGIME DAS PROJEÇÕES (SAC-626, 2026-11-30, D_POSTMERGE_WRITER_LIGADO_2026_11) ─────────────────────────
# `inpr` (default de todo repo): projeção defasada é HARD, como sempre. `postmerge` (só o core, com o
# escritor pós-merge instalado): a DEFASAGEM vira SOFT com o código `[projeção/ESCRITOR-POS-MERGE]`, porque
# quem a fecha é o escritor na main; QUEBRA de gerador e projeção AUSENTE seguem HARD em qualquer regime.
# A chave dupla e o «ambiente só aperta» vivem em onion_projection_mode (onion-regen-lib.sh).
PROJECTION_MODE=inpr
if [ -r "${SCRIPT_DIR}/onion-regen-lib.sh" ]; then
  PROJECTION_MODE="$( . "${SCRIPT_DIR}/onion-regen-lib.sh" >/dev/null 2>&1; onion_projection_mode "${REPO_ROOT}" 2>/dev/null || printf inpr)"
fi
case "${PROJECTION_MODE}" in postmerge) : ;; *) PROJECTION_MODE=inpr ;; esac
# _drift_sev → a severidade da DEFASAGEM de projeção neste regime (use SÓ no ramo «gerou e divergiu»)
_drift_sev() { if [ "${PROJECTION_MODE}" = postmerge ]; then printf SOFT; else printf HARD; fi; }
# _drift_tag → o prefixo que diz POR QUE a defasagem não reprova (vazio no regime inpr)
_drift_tag() {
  [ "${PROJECTION_MODE}" = postmerge ] || return 0
  printf '%s' "[projeção/ESCRITOR-POS-MERGE] neste repo a projeção é escrita na main pelo escritor pós-merge e o PR não a regenera; isto é só informação — "
}
IS_LEAF=0;    _stamp_has "^[[:space:]]*role:[[:space:]]*adopted${_ROLE_TAIL}" && IS_LEAF=1
# ── ADOTANTE `standalone` NÃO É PORTA `standalone` (2026-10-13): o MODO PORTA vem de `kind: door` ──
# O aviso acima continua de pé para a PORTA: `onion-standalone` (carimbo `role: standalone` +
# `kind: door`) segue IS_DERIVED=0 e é julgada inteira. O que mudou é o ADOTANTE. O `role:` do
# carimbo responde a DUAS perguntas — o CORTE de transporte (o `--update` lê o papel para não trazer
# de volta os ~70 arquivos de adoção e federação) e, aqui, "sou porta?". As duas se contradiziam:
# `/meta:adopt --role standalone` grava `role: standalone` de propósito (o corte), e este porteiro o
# lia como porta e julgava o adotante como a fonte. Medido em 2026-10-13: a mesma árvore de um adotante,
# trocando SÓ o carimbo `adopted`→`standalone`, ia de 0 a 16 HARD (REGRAS 16, 19, 22 e 37 cobrando
# do produto dele contagens e plugins do core). Destino já selado pelo maestro em 2026-10-11:
# `kind: door` = PORTA; sem ele = ADOTADO. Então `standalone` SEM `kind: door` é adotado-folha com o
# corte standalone — o corte segue lendo `role:` (vendor-manifest.sh, load-manifest.sh), a
# identidade passa a ler `kind:`. Folha também: um standalone não leva a maquinaria de adoção e não
# vendoriza para ninguém, como o `adopted` (REGRA 36 (Superfície VENDORIZADA sem nome comercial de
# cliente)). Quem escrever `kind: door` num adotante para fugir de guarda ganha o CONTRÁRIO: volta a
# ser julgado como porta, mais guardas e não menos.
if _stamp_has "^[[:space:]]*role:[[:space:]]*standalone${_ROLE_TAIL}" \
   && ! _stamp_has '^[[:space:]]*kind:[[:space:]]*door([[:space:]]|$)'; then
  IS_DERIVED=1; IS_LEAF=1
fi

# ---------------------------------------------------------------------------
# Contadores de violações
# ---------------------------------------------------------------------------
HARD_COUNT=0
SOFT_COUNT=0
TOTAL_COUNT=0

# ---------------------------------------------------------------------------
# Modo --fix: além de detectar, REESCREVE as contagens divergentes para a SSOT.
# Sem --fix o script é puramente diagnóstico (comportamento histórico).
# ---------------------------------------------------------------------------
FIX_MODE=0
ONLY_PATH=""        # --only=<abspath>: escopa a varredura a UM arquivo (acelera o selftest: O(fixtures×1))
for _arg in "$@"; do
  case "${_arg}" in
    --fix) FIX_MODE=1 ;;
    --only=) _LINT_SUMMARY_REACHED=1; echo "ERRO: --only= sem arquivo — nada foi varrido (vazio varreria o repo inteiro)" >&2; exit 2 ;;
    --only=*) ONLY_PATH="${_arg#--only=}" ;;
    -h|--help) _LINT_SUMMARY_REACHED=1; sed -n '/^# Uso  /,/^# Saída  /{/^# Saída  /!s/^# \{0,1\}//p}' "${BASH_SOURCE[0]}"; exit 0 ;;
    # ignorar o que não conhece varria o repo inteiro no lugar do pedido: «--only x», com espaço, dava o verde de outra pergunta
    *) _LINT_SUMMARY_REACHED=1; echo "ERRO: argumento desconhecido: '${_arg}' — nada foi varrido (o uso está em --help)" >&2; exit 2 ;;
  esac
done
# Normaliza --only para ABSOLUTO (a checagem de pertencimento compara com raízes
# absolutas; caminho relativo casaria nada → falso-verde silencioso). Arquivo
# inexistente → aborta (não deixar um escopo quebrado "passar" vazio).
if [ -n "${ONLY_PATH}" ]; then
  case "${ONLY_PATH}" in
    /*) ;;
    *) ONLY_PATH="$(cd "$(dirname "${ONLY_PATH}")" 2>/dev/null && pwd)/$(basename "${ONLY_PATH}")" ;;
  esac
  # A6 (revisor independente, 2026-09-24): esta e a UNICA saida legitima antes do sumario, e sem o
  # flag ela herdava o banner `MORREU` dizendo "as violacoes acima sao PARCIAIS" e "rode bash -x" —
  # diagnostico enganoso num caso onde nada foi varrido e a causa e o ARGUMENTO. O rc 2 esta certo
  # (nao pude julgar); errado era o texto. Ligar o flag aqui deixa o trap calado e preserva o rc.
  # dispositivo de caractere (a montagem do sandbox do Claude Code, ver _CHARDEV_TYPE) não é "inexistente": nomeia a causa
  [ -c "${ONLY_PATH}" ] && { _LINT_SUMMARY_REACHED=1; echo "ERRO: --only: ${ONLY_PATH} é DISPOSITIVO DE CARACTERE (montagem do sandbox do Claude Code), não artefato — nada a julgar" >&2; exit 2; }
  [ -f "${ONLY_PATH}" ] || { _LINT_SUMMARY_REACHED=1; echo "ERRO: --only: arquivo inexistente: ${ONLY_PATH}" >&2; exit 2; }
fi
FIXED_FILES=0
declare -a FIX_LOG=()

# ---------------------------------------------------------------------------
# Escopo único do inventário — predicado COMPARTILHADO por detecção (REGRA 16)
# e correção (--fix). Extraí-lo garante que o --fix NUNCA toque um arquivo que
# a detecção isenta (materials/marketing, análises datadas, snapshots, a SSOT).
# Retorna 0 (sucesso) = EXCLUIR; 1 = incluir na varredura de contagem.
# ---------------------------------------------------------------------------
inventory_scope_excluded() {
  local f="$1"
  case "${f}" in
    */docs/analysis/*|*/.claude/sessions/*|*/docs/materials/*|*/docs/onion/inventory.md|*/validation/fixtures/*) return 0 ;;
    # canais de mail (co-evolução): sinais relayados do adotante + relatórios downstream CITAM números
    # do produto alheio ('100+ agentes' do sistema do adotante) — não são claims do inventário Onion.
    # Mesma doutrina do adopter-aware abaixo, mas vale inclusive no core (role: source). Sinal de campo 2026-07-25.
    */docs/evolution/inbox/*|*/docs/evolution/inbound/*) return 0 ;;
  esac
  # Adopter-aware: num repo DERIVADO (role: adopted|hub|decoupled), SÓ os docs Onion VENDORIZADOS podem
  # legitimamente afirmar contagens do inventário Onion. Os docs de PRODUTO do adotante (docs/specs,
  # docs/architecture, CLAUDE.md próprio, relatórios em docs/evolution/, …) falam do sistema DELE —
  # 'N agentes' ali é do produto, não do Onion. Falso-positivo REAL: um adotante (2026-07-24) tinha
  # docs/specs/capability-registry.md com '100+ agentes' do próprio produto. Restringe a varredura à
  # superfície Onion. No core (role: source) NÃO se aplica — todos os docs são Onion. [[fix-must-become-mechanism]]
  if [ "${IS_DERIVED}" -eq 1 ]; then
    case "${f}" in
      # Varre o que é DO ALVO e REGENERÁVEL: docs/onion/ (inventory.md e graph.md nascem do
      # filesystem dele) e o CLAUDE.onion.md dele. Aí a contagem é claim sobre a instalação DELE.
      */docs/onion/*|*/CLAUDE.onion.md) : ;;
      # NÃO varre a prosa VENDORIZADA do core (knowledge-base, meta-specs, sdaal): ela viaja
      # INTACTA e afirma sobre o FRAMEWORK, não sobre a instalação do adotante. Gateá-la contra o
      # inventário do alvo é comparar maçã com laranja — e o defeito não é teórico:
      # MEDIDO 2026-08-06 num adotante que tem 1 KB e 1 skill PRÓPRIAS: o vendorizado
      # onion-framework-identity.md diz 90 KBs / 11 skills (verdade sobre o core) e o inventário
      # regenerado dele diz 91 / 12 (verdade sobre ele) → 3 HARD permanentes, insolúveis no alvo,
      # porque "consertar" significaria editar prosa do core que o próximo update sobrescreve.
      # Todo adotante com artefato próprio nasce vermelho. [[fix-must-become-mechanism]]
      */docs/knowledge-base/*|*/docs/meta-specs/*|*/docs/sdaal/*) return 0 ;;
      *) return 0 ;;                                                    # doc de produto do adotante → exclui
    esac
  fi
  if grep -qiE '^(status:[[:space:]]*snapshot|type:[[:space:]]*(adr|evolution-backlog))' "${f}" 2>/dev/null; then
    return 0
  fi
  return 1
}

# ---------------------------------------------------------------------------
# _find — wrapper de find que honra --only=<arquivo>. Sem --only, é find normal.
# Com --only, emite SÓ o arquivo-alvo, e apenas se ele estiver sob uma das raízes
# da regra — preservando a semântica de escopo de cada regra (regra cujo alvo
# está fora das suas raízes → não varre nada, idêntico ao find real que não
# acharia o arquivo lá). Convenção: raízes vêm ANTES dos predicados (que começam
# com '-' ou '!'). É o que dá ao selftest O(fixtures × 1) em vez de
# O(fixtures × repo-inteiro) — mesma cobertura, segundos em vez de minutos.
# ---------------------------------------------------------------------------
_find() {
  local roots=() preds=()
  while [ $# -gt 0 ]; do
    case "$1" in
      # '(' ')' ',' também iniciam EXPRESSÃO do find, não são raízes. Sem eles, o '(' de
      # uma regra agrupada vazava para roots[] e mudava a forma da expressão montada
      # abaixo — o -prune passava a imprimir o DIRETÓRIO podado, e o `wc -l < "$dir"`
      # do chamador morria com "Is a directory" (medido 2026-08-04, regra 5c).
      -*|'!'|'('|')'|',') preds=("$@"); break ;;
      *) roots+=("$1"); shift ;;
    esac
  done
  if [ -n "${ONLY_PATH}" ]; then
    local r
    for r in "${roots[@]}"; do
      case "${ONLY_PATH}" in
        "${r}"/*|"${r}") find "${ONLY_PATH}" ! "${_CHARDEV_TYPE[@]}" "${preds[@]}"; return ;;
      esac
    done
    return 0   # alvo fora das raízes desta regra → nada a varrer
  fi
  # Poda .claude/worktrees/ (git worktrees locais, gitignored) — não são artefatos
  # do framework; varrê-los gera falso-positivo local (o CI nunca os vê). Prune ANTES
  # dos preds: '-o' curto-circuita p/ o alvo podado; o lado direito preserva -print0.
  #
  # ÂNCORA OBRIGATÓRIA (${CLAUDE_DIR}, não glob global): o padrão anterior
  # '*/.claude/worktrees/*' casava por SUFIXO, então quando o próprio lint rodava de
  # DENTRO de um worktree ele podava a árvore que estava varrendo — 0 agentes varridos,
  # sem uma linha de aviso, e o pre-commit morria. Não é caso de borda: Claude Code cria
  # worktree nativo em .claude/worktrees/ desde a v2.1.49, e worktree-convention-2026.md
  # registra esse caminho como o canônico para worktree de harness. Ancorado em
  # CLAUDE_DIR o predicado poda os worktrees do checkout que está sendo varrido e
  # NUNCA a si mesmo (de dentro do worktree, ${CLAUDE_DIR}/worktrees nem existe).
  # Guardado por check_scan_sanity() (REGRA 54) — se esta poda voltar a se comer, o
  # gate reprova ALTO em vez de passar verde.
  #
  # `! -type c` — DISPOSITIVO DE CARACTERE NÃO É ARTEFATO (medido pela curadoria em 2026-11-06, Claude
  # Code 2.1.319 com o sandbox ligado): o sandbox monta /dev/null, sem permissão de leitura, sobre uma
  # lista FIXA de caminhos do projeto (.claude/loop.md, .claude/launch.json, .claude/scheduled_tasks.json,
  # .claude/output-styles, .claude/routines, .mcp.json, .gitconfig…). `-name '*.md'` casa o `loop.md`
  # dispositivo, o `awk` que o abre morre com "Permission denied" e o lint inteiro sai rc=2 — todo commit
  # do adotante com sandbox parava. Só o dispositivo é pulado: arquivo REGULAR ilegível segue chegando ao
  # leitor e reprovando, que é defeito real. O total pulado vira uma linha no sumário (_count_char_devices).
  # O predicado vem DEPOIS do `-prune -o` (é do lado que imprime) e ANTES dos preds do chamador, que podem
  # terminar em -print0: o teste falso curto-circuita o E e o caminho não sai. Por que `-xtype` e não
  # `-type` está em _CHARDEV_TYPE (o `-type c` do GNU find NÃO vê a montagem — medido).
  find "${roots[@]}" -path "${CLAUDE_DIR}/worktrees/*" -prune -o ! "${_CHARDEV_TYPE[@]}" "${preds[@]}"
}

# _count_char_devices — quantos DISPOSITIVOS DE CARACTERE (a assinatura do sandbox do Claude Code) moram no repo
# varrido, fora de .git/, node_modules/ e .claude/worktrees/ — o mesmo universo das raízes do _find, que pula
# dispositivo em QUALQUER raiz (não só em .claude/). Pular em silêncio seria a guarda decidir sozinha o que não
# olhou; a linha "Pulados" no sumário torna o pulo visível e auditável.
_count_char_devices() {
  # `|| true` dentro do grupo: sob pipefail, um diretório ilegível em qualquer canto daria rc=1 ao find e mataria
  # o lint NO SUMÁRIO — a contagem é informativa e não pode virar a morte que ela existe para explicar
  { find "${REPO_ROOT}" \( -name .git -o -name node_modules -o -path "${CLAUDE_DIR}/worktrees" \) -prune \
      -o "${_CHARDEV_TYPE[@]}" -print 2>/dev/null || true; } | wc -l | tr -d ' '
}

# ===========================================================================
# REGRA 54 — A varredura ENXERGA o que existe (guarda-das-guardas) [HARD]
# previne: gate que varre ZERO arquivo e mesmo assim reporta OK — verde sem ter olhado
#   Toda regra deste lint responde "achei violação?". NENHUMA respondia "eu cheguei a
#   olhar?". São perguntas diferentes, e a segunda é a que falha em silêncio: uma
#   varredura cega devolve zero violações, que é indistinguível de conformidade.
#   Medido em 2026-08-04, rodando o lint de dentro de um worktree de harness: 0 dos 51
#   agentes varridos, nenhum aviso — o gate teria dito "OK ✓" tendo verificado nada
#   (só não disse porque uma regra vizinha morreu antes, por acaso).
#   A cura NÃO é consertar aquela poda (isso é o F2): é exigir que a varredura PROVE
#   ter visto. O chão de verdade vem do safe-count.sh, o helper que nasceu em
#   2026-08-03 justamente para "zero" e "falhou" nunca mais colidirem — e que até aqui
#   nenhuma das 38 guardas usava, só o selftest. O antídoto existia, sem estar ligado.
#   Cobre de uma vez as duas formas de cegueira que se manifestam igual: poda que se
#   come (o worktree) e raiz que nunca entra (escopo). A forma SEMÂNTICA — veredito que
#   não cobre a dimensão do erro — é outra natureza e não se resolve aqui.
#   [[fix-must-become-mechanism]]
# ===========================================================================
check_scan_sanity() {
  # Sob --only=<arquivo> a varredura é escopada DE PROPÓSITO: raiz que não contém o alvo
  # devolve zero, e isso é a semântica declarada do modo, não cegueira. Acusar aqui seria
  # falso-positivo — foi o que o selftest (rules-registry (f)) pegou ao estrear esta regra.
  # Não é fail-open: --only nunca alega cobertura total; quem gateia o CI é a passada cheia.
  if [ -n "${ONLY_PATH}" ]; then return; fi

  local helper="${REPO_ROOT}/.claude/utils/safe-count.sh"
  if [ ! -f "${helper}" ]; then
    violation "HARD" "${helper}" "[varredura-sa] safe-count.sh ausente — sem chão de verdade a sanidade da varredura não é verificável (erro viraria número, que é o que ele existe para impedir)"
    return
  fi
  # shellcheck source=/dev/null
  . "${helper}"

  local root dir real seen
  for root in agents commands skills utils rules; do
    dir="${CLAUDE_DIR}/${root}"
    [ -d "${dir}" ] || continue     # superfície ausente tem regra própria; aqui não é o assunto
    if ! real="$(count_files "${dir}" '*.md')"; then
      violation "HARD" "${dir}" "[varredura-sa] o chão de verdade quebrou em ${root}/ — count_files falhou, e um erro engolido aqui viraria 'zero arquivos' silencioso"
      continue
    fi
    [ "${real}" -gt 0 ] || continue  # vazio DE VERDADE: nada a exigir da varredura
    # se _find quebrar, o resultado é 0 — e 0 é exatamente a condição que reprova.
    # Por isso aqui não há 2>/dev/null: falha tem de aparecer, não virar número.
    seen="$(_find "${dir}" -name '*.md' -print | wc -l | tr -d ' ')"
    if [ "${seen}" -eq 0 ]; then
      violation "HARD" "${dir}" "[varredura-sa] a varredura enxergou 0 arquivos em ${root}/, mas existem ${real} — o gate está CEGO nesta superfície e reportaria OK sem ter olhado (causas conhecidas: poda que casa a própria árvore varrida, raiz errada, ou predicado do find vazando para as raízes em _find)"
    fi
  done
}

# ---------------------------------------------------------------------------
# Função auxiliar: emitir violação
# ---------------------------------------------------------------------------
# ── Nome junto do número (reforço do maestro 2026-09-03: "REGRA 65" sozinho não diz o que é) ────────────
# Toda linha VIOLATION sai como "REGRA N (Título): mensagem". O título vem do cabeçalho `# REGRA N — Título [SEV]`
# deste arquivo, e a regra de uma mensagem sem prefixo é a da função que chamou violation() — a MESMA associação
# que rules-registry.sh usa (o 1º `nome() {` após o cabeçalho). Mecanismo, não disciplina: quem lê o lint não
# precisa abrir lint-rules.md para saber de que regra se trata.
declare -A RULE_TITLE=() RULE_OF_FUNC=() RULE_APPLIES=() RULE_NA_SEEN=(); RULE_MAP_BUILT=0; NA_COUNT=0; NA_RULES=""

_rule_map_build() {
  RULE_MAP_BUILT=1
  local line n t fn pend="" cur=""
  while IFS= read -r line; do
    case "${line}" in
      "# REGRA "[0-9]*" — "*)
        n="${line#\# REGRA }"; n="${n%% *}"; t="${line#*— }"; t="${t% \[*}"
        RULE_TITLE["${n}"]="${t}"; pend="${n}"; cur="${n}" ;;
      "# aplica-se:"*)
        # APLICABILIDADE POR PAPEL (SAC-149): os papéis em que a regra tem OBJETO, declarados no docstring
        # (o rules-registry.sh os valida e projeta). Fora deles a regra sai como "não se aplica", nunca SOFT.
        # só no DOCSTRING (antes do 1º `nome() {` da regra), como o rules-registry.sh lê: aceitar a linha dentro
        # da função deixava uma 2ª declaração calar a regra no core com o registro verde (passada adversarial)
        [ -n "${pend}" ] && { t="${line#\# aplica-se:}"; t="${t//,/ }"; RULE_APPLIES["${pend}"]="$(printf '%s' "${t}" | tr -s ' ')"; } ;;
      [a-z_]*"() {"*)
        if [ -n "${pend}" ]; then fn="${line%%(*}"; RULE_OF_FUNC["${fn}"]="${pend}"; pend=""; fi ;;
    esac
  done < "${BASH_SOURCE[0]}"
}
_rule_label() {   # $1 = mensagem · $2 = função chamadora → mensagem com "REGRA N (Título)" na frente
  local rule="$1" caller="$2" n="" t=""
  [ "${RULE_MAP_BUILT}" = 1 ] || _rule_map_build
  if [[ "${rule}" =~ ^REGRA\ ([0-9]+) ]]; then n="${BASH_REMATCH[1]}"; else n="${RULE_OF_FUNC[${caller}]:-}"; fi
  [ -n "${n}" ] && t="${RULE_TITLE[${n}]:-}"
  if [ -z "${t}" ]; then printf '%s' "${rule}"; return 0; fi
  case "${rule}" in
    "REGRA ${n} ("*) printf '%s' "${rule}" ;;                                   # já vem com título
    "REGRA ${n}"*)   printf '%s' "REGRA ${n} (${t})${rule#REGRA ${n}}" ;;      # número sem título → insere
    *)               printf '%s' "REGRA ${n} (${t}): ${rule}" ;;               # sem prefixo → prefixa pela função
  esac
}

# ══ NÃO SE APLICA — aplicabilidade por papel DECLARADA (SAC-149, 2026-10-15) ═══════════════════════════
# Medido no --update de um adotante: as REGRAS 85 e 92 saíam SOFT "não pôde julgar" porque o objeto delas (o
# members.yaml, registro do core) não viaja — ruído que ensina a ler SOFT como ruído, e a mensagem da 85 ainda
# mandava rodar um ops/ que o adotante não tem. O recorte por MENSAGEM abaixo (`_without_object_for_role`) só
# rebaixa HARD para SOFT; a regra que NÃO TEM OBJETO no papel declara isso no docstring (`# aplica-se: source`),
# e aqui ela NÃO RODA e sai contada à parte. Na fonte (`source`, sem kind: door) toda regra aplica: o
# rules-registry.sh recusa `# aplica-se:` sem `source`, então nenhuma regra fica sem julgar no core.
_rule_na_here() {  # $1=número da REGRA → 0 se ela NÃO se aplica ao papel deste repo
  [ "${RULE_MAP_BUILT}" = 1 ] || _rule_map_build
  local _ap="${RULE_APPLIES[$1]:-}"
  [ -n "${_ap}" ] || return 1
  case " ${_ap} " in *" $(_role) "*) return 1 ;; esac
  return 0
}
_rule_na_record() {  # $1=número → conta UMA vez e imprime a linha "NÃO SE APLICA"
  [ -n "${RULE_NA_SEEN[$1]:-}" ] && return 0
  RULE_NA_SEEN["$1"]=1; NA_COUNT=$(( NA_COUNT + 1 )); NA_RULES="${NA_RULES:+${NA_RULES}, }$1"
  echo "NÃO SE APLICA: REGRA $1 (${RULE_TITLE[$1]:-?}) — papel '$(_role)' fora de [${RULE_APPLIES[$1]# }] (declarado no docstring; não é aprovação nem aviso)"
}
# primeira linha de uma guarda com `# aplica-se:` — a guarda não roda fora do papel dela
_na_for_role() {
  [ "${RULE_MAP_BUILT}" = 1 ] || _rule_map_build
  local _n="${RULE_OF_FUNC[${FUNCNAME[1]:-}]:-}"
  [ -n "${_n}" ] && _rule_na_here "${_n}" || return 1
  _rule_na_record "${_n}"; return 0
}

# ══ RECORTE POR PAPEL — "não pude julgar" não é a mesma coisa em todo repo ════════════════════
# Medido 2026-09-17, na 1ª sessão REAL dentro da porta pública: o lint dela acusava HARD em guardas
# que declaravam honestamente NÃO TER JULGADO — sem `.kg.yaml`, sem `members.yaml`, sem PR. As
# guardas estavam certas em não passar em silêncio; erradas em tratar AUSÊNCIA LEGÍTIMA como
# defeito. Uma porta que não recebe o corpus do core não pode ser cobrada pela validade dele.
#
# ⚠️ E NÃO VIRA SILÊNCIO — seria trocar um fail-closed por um fail-open. Vira SOFT com classe
# PRÓPRIA (`[papel/SEM-OBJETO]`), que aparece no sumário, é contável, e diz o papel e a classe. A
# distinção que importa: no repo-FONTE a mesma ausência continua HARD, porque ali ela É defeito.
_ROLE_OF_THIS_REPO=""
_role() {
  [ -n "${_ROLE_OF_THIS_REPO}" ] && { printf '%s' "${_ROLE_OF_THIS_REPO}"; return; }
  # ⚠️ LÊ O STAMP DIRETO, não invoca o `onion-version.sh`. Duas razões, e a segunda é a que me
  # custou uma depuração: (1) `violation()` roda centenas de vezes e cada chamada abriria um bash;
  # (2) o predicado é consultado de DENTRO de `$( )`, e ali o cache nunca persiste — o custo vira
  # o caminho quente. O stamp é a mesma fonte que o `onion-version.sh` lê; ler o dado é mais
  # barato e mais previsível que perguntar ao script que o lê.
  local stamp="${REPO_ROOT}/.claude/.onion-version"
  if [ -f "${stamp}" ]; then
    _ROLE_OF_THIS_REPO="$(awk '/^role:/{print $2; exit}' "${stamp}" 2>/dev/null)"
  fi
  [ -n "${_ROLE_OF_THIS_REPO}" ] || _ROLE_OF_THIS_REPO="source"
  # a porta `source` (kind: door) não é a fonte: a ausência de objeto nela é legítima como em toda porta
  # (grep direto no stamp, sem `_stamp_has`: a bancada role_scope extrai SÓ este bloco e o roda isolado)
  if [ "${_ROLE_OF_THIS_REPO}" = "source" ] && grep -qE '^[[:space:]]*kind:[[:space:]]*door([[:space:]]|$)' "${stamp}" 2>/dev/null; then
    _ROLE_OF_THIS_REPO="source-door"
  fi
  printf '%s' "${_ROLE_OF_THIS_REPO}"
}
# ── QUEM PUBLICA O MARKETPLACE (2026-10-10, F2 das portas) ──────────────────────────────────────
# As REGRAS 37 e 76 julgam o catálogo de publicação do core (.claude-plugin/marketplace.json; até a F4 das
# portas, 2026-10-10, a REGRA 19 (Plugins de vertical sincronizados com as fontes) julgava também o plugins/ versionado, que saiu do core). Até
# a F2 só o adotante e o hub as pulavam (IS_DERIVED); o standalone não levava utils/marketplace e elas
# não tinham o que ler. Com a matriz, o standalone LEVA utils/marketplace (o /meta:create-vertical o usa)
# e as duas regras passaram a reprovar a porta por não ter o marketplace que ela não publica — 21 HARD
# medidos na materialização de 2026-10-10. A pergunta certa não é "este repo é derivado?" (IS_DERIVED,
# que é porteiro de 17 guardas e o standalone NÃO pode entrar nele), é "este repo publica o marketplace?":
# sim na fonte (`source`), e em qualquer papel que de fato tenha o catálogo na raiz. Fora disso, nada a
# julgar. No core o catálogo existe e o papel é `source`, logo a cobrança ali não muda.
# ⚠️ E A PORTA `source` NÃO É O CORE: a onion-core se carimba `role: source` com `kind: door` e não leva
# o catálogo. Pelo papel ela seria cobrada pelo marketplace que não publica (12 HARD, medido pela passada
# adversarial). Porta (`kind: door`) responde pelo catálogo, nunca pelo papel.
_publishes_marketplace() {
  if [ "$(_role)" = "source" ] && ! _stamp_has '^[[:space:]]*kind:[[:space:]]*door([[:space:]]|$)'; then return 0; fi
  [ -f "${REPO_ROOT}/.claude-plugin/marketplace.json" ]
}
# A ausência só é LEGÍTIMA se o objeto de fato não existe E o papel não é a fonte. Existir-e-estar-
# quebrado continua HARD em qualquer papel: o recorte é sobre NÃO RECEBER, nunca sobre "está ruim".
_without_object_for_role() {
  local msg="$1"
  [ "$(_role)" = "source" ] && return 1
  case "${msg}" in
    *kg-selo/ISENCAO*|*kg-parity/NAO-MEDIDO*|*kg-yaml/NAO-VERIFICADO*|*kg-verificacao/*)
      [ -z "$(git -C "${REPO_ROOT}" ls-files '*.kg.yaml' 2>/dev/null | head -1)" ] && return 0 ;;
    *review-artifact/ISENCAO*)
      return 0 ;;   # PR é do fluxo do core; porta/adotante não tem o mesmo objeto
    *REGRA\ 85*|*door-staleness*)
      [ ! -f "${REPO_ROOT}/docs/evolution/federation/members.yaml" ] && return 0 ;;
    *frescor-doutrinário/CATRACA-INDISPONIVEL*)
      return 0 ;;   # a catraca do core nasce do corpus DELE; o alvo emite a própria
  esac
  return 1
}

violation() {
  local severity="$1"   # HARD | SOFT
  local file="$2"
  local rule="$3"
  local _vn=""
  if [[ "${rule}" =~ ^REGRA\ ([0-9]+) ]]; then _vn="${BASH_REMATCH[1]}"; else [ "${RULE_MAP_BUILT}" = 1 ] || _rule_map_build; _vn="${RULE_OF_FUNC[${FUNCNAME[1]:-}]:-}"; fi
  if [ -n "${_vn}" ] && _rule_na_here "${_vn}"; then _rule_na_record "${_vn}"; return 0; fi

  if [ "${severity}" = "HARD" ] && _without_object_for_role "${rule}"; then
    severity="SOFT"
    rule="[papel/SEM-OBJETO] papel '$(_role)' não recebe o objeto desta guarda — ${rule}"
  fi

  # Caminho relativo à raiz do repo para mensagens mais legíveis
  local rel_file="${file#${REPO_ROOT}/}"
  rule="$(_rule_label "${rule}" "${FUNCNAME[1]:-}")"

  echo "VIOLATION: ${rel_file}: ${rule}"
  TOTAL_COUNT=$(( TOTAL_COUNT + 1 ))

  if [ "${severity}" = "HARD" ]; then
    HARD_COUNT=$(( HARD_COUNT + 1 ))
    # QUAIS são as HARD (2026-10-07): a linha VIOLATION não diz a severidade, e o sumário só CONTA — o
    # motor reprovava com "HARD=1" e a sessão relintava a árvore inteira para descobrir qual (4x num dia).
    # O formato da linha fica intacto (o pre-push e a bancada leem `^VIOLATION`); quem quer a lista pede
    # por esta variável.
    # `if`, NUNCA `[ ] && echo` como última instrução: sem a variável, o `&&` devolvia 1, a função
    # `violation()` retornava 1 e o lint ABORTAVA (todas as faixas do CI no PR #944).
    if [ -n "${ONION_LINT_HARD_FILE:-}" ]; then echo "VIOLATION: ${rel_file}: ${rule}" >> "${ONION_LINT_HARD_FILE}"; fi
  else
    SOFT_COUNT=$(( SOFT_COUNT + 1 ))
  fi
}

# ---------------------------------------------------------------------------
# _gen_into — roda um GERADOR e separa QUEBRA de DRIFT.
#
# O padrão anterior era `bash "${gen}" > "${tmp}" 2>/dev/null || true`: engolia o exit
# code E o stderr. O diff seguinte comparava a saída VAZIA de um gerador quebrado com o
# arquivo bom e concluía "desatualizado — regenere". A mensagem então MANDAVA sobrescrever
# o arquivo correto com o vazio. Falha aberta que vira falha DESTRUTIVA: quem obedecesse
# a própria guarda perdia o conteúdo.
#
# Medido em 2026-08-04: sob hook do git em worktree, GIT_DIR absoluto fazia
# `git -C <subdir> rev-parse --show-toplevel` devolver o subdir; os geradores não achavam
# members.yaml e emitiam zero byte. 4 falsos "desatualizado" de uma vez.
#
# Uso: _gen_into <tmp> <arquivo-rastreado> <rótulo> -- <comando...>
#   rc 0 → gerou algo utilizável, siga para o diff
#   rc 1 → QUEBROU; a violação certa já foi emitida e NÃO diz "regenere"
# ---------------------------------------------------------------------------
_gen_into() {
  local tmp="$1" tracked="$2" label="$3"; shift 3
  [ "${1:-}" = "--" ] && shift
  local err rc=0
  err="$(mktemp)"
  "$@" > "${tmp}" 2>"${err}" || rc=$?
  if [ "${rc}" -ne 0 ]; then
    violation "HARD" "${label}" "o GERADOR falhou (exit ${rc}) — NÃO regenere por cima: sobrescreveria o arquivo bom com saída inválida. stderr: $(head -c 300 "${err}" | tr '\n' ' ')"
    rm -f "${err}"; return 1
  fi
  if [ ! -s "${tmp}" ] && [ -s "${tracked}" ]; then
    violation "HARD" "${label}" "o GERADOR devolveu saída VAZIA e o arquivo rastreado tem conteúdo — isto é QUEBRA, não drift. NÃO regenere por cima: zeraria o arquivo. stderr: $(head -c 300 "${err}" | tr '\n' ' ')"
    rm -f "${err}"; return 1
  fi
  rm -f "${err}"; return 0
}

# ===========================================================================
# REGRA 1 — Frontmatter de agente: name:, description:, tools: obrigatórios [HARD]
# previne: agente sem name/description/tools obrigatórios — não carrega nem roteia direito
# ===========================================================================
check_agent_frontmatter() {
  while IFS= read -r -d '' agent; do
    local missing=""

    grep -q "^name:" "${agent}"        || missing="${missing} name:"
    grep -q "^description:" "${agent}" || missing="${missing} description:"
    grep -q "^tools:" "${agent}"       || missing="${missing} tools:"

    if [ -n "${missing}" ]; then
      violation "HARD" "${agent}" "frontmatter de agente incompleto — campos ausentes:${missing} — copie do template .claude/commands/common/templates/agent-template.md"
    fi
  done < <(_find "${CLAUDE_DIR}/agents" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 2 — Frontmatter de comando: description: obrigatório [HARD]
# previne: comando sem description — invisível/ambíguo no menu
#           (exceto arquivos em common/ e arquivos README.md)
# ===========================================================================
check_command_description() {
  while IFS= read -r -d '' cmd; do
    if ! grep -q "^description:" "${cmd}"; then
      violation "HARD" "${cmd}" "frontmatter de comando sem description: — copie do template .claude/commands/common/templates/command-template.md"
    fi
  done < <(
    _find "${CLAUDE_DIR}/commands" -name "*.md" \
      ! -path "*/common/*"   \
      ! -name "README.md"    \
      -print0 2>/dev/null
  )
}

# ===========================================================================
# REGRA 3 — Campo model: restrito à allowlist sonnet|opus|haiku|fable [HARD]
# previne: model fora da allowlist embarcado num artefato
#           Era denylist de 1 item (gpt-4) para um campo que na prática é
#           allowlist fechada de 3-4 valores — 'model: gpt-5', 'o3' ou
#           'claude-3-opus' passariam hoje, sem barrar nada além do literal
#           'gpt-4'. Allowlist medida contra o uso real (153 arquivos com
#           frontmatter): sonnet/opus/haiku; 'fable' é o 4o valor documentado
#           pela SSOT dos templates (command-template.md e agent-template.md).
#           Checa SÓ o `model:` do FRONTMATTER real (entre o par de '---' no
#           TOPO do arquivo) — não o corpo, onde exemplos ilustrativos
#           ('model: [sonnet|opus]' em agent-creator-specialist.md,
#           'model: sonnet|opus|haiku' em onion-patterns/SKILL.md) usam a
#           sintaxe como PROSA, não como valor de campo, e disparariam
#           falso-positivo sob varredura ingênua do arquivo inteiro.
# ===========================================================================
check_no_gpt4_model() {
  while IFS= read -r -d '' file; do
    local model_line token
    model_line="$(awk 'NR==1 && $0=="---" { infm=1; next } infm && $0=="---" { exit } infm && /^model:/ { print; exit }' "${file}")"
    [ -n "${model_line}" ] || continue
    token="$(printf '%s' "${model_line}" | sed -E 's/^model:[[:space:]]*//' | awk '{print $1}')"
    case "${token}" in
      sonnet|opus|haiku|fable) : ;;
      *) violation "HARD" "${file}" "campo model: fora da allowlist (sonnet|opus|haiku|fable): '${token}' — troque '${token}' por um destes quatro valores" ;;
    esac
  done < <(_find "${CLAUDE_DIR}" -name "*.md" ! -path "*/validation/fixtures/*" -print0 2>/dev/null)
}

# ===========================================================================
# [NUMERO APOSENTADO] A regra 4 foi REMOVIDA em 2026-08-03 — não reutilizar o número.
#   (o cabeçalho não usa a forma "# REGRA N —" de propósito: o parser do
#    rules-registry a capturaria como regra VIVA sem `previne:` e o gerador
#    falharia com exit 2 — foi o que aconteceu na 1a tentativa desta remoção)
#   Guardava a string `mcp_onion-orchestrator` — um componente VAPORWARE que nunca
#   existiu como uso real. Medido: zero ocorrências vivas; a guarda precisava de 3
#   exclusões auto-referenciais só para não se acusar (o próprio script, o registro
#   gerado e as fixtures). Guardava contra algo que NUNCA aconteceu.
#   A generalização proposta ("MCP declarado que não está no .mcp.json") foi avaliada
#   e REFUTADA: não existe .mcp.json neste repo, e as duas generalizações naturais já
#   são cobertas pela REGRA 12 (formato mcp__server__tool; MCP de provider no tools:).
#   Sem espaço próprio e sem dano medido → gated-until-trigger manda remover.
#   Contraste deliberado com as REGRAS 13/14 (dialeto Cursor), MANTIDAS na mesma
#   rodada: aquele dialeto EXISTIU em 49 agentes e foi migrado — guarda contra o que
#   já aconteceu é catraca de regressão, não profilaxia especulativa.
# ===========================================================================
# ===========================================================================
# REGRA 5 — Limites de linhas (por TIPO de artefato — tamanho saudável ≠ número universal) [HARD + SOFT]
# previne: artefato inchado muito além do saudável para o seu tipo
#           Agente  > 1500 linhas → HARD
#           Comando > 800  linhas → HARD  (common/templates e common/prompts isentos)
#           SDAAL núcleo (interface/types/factory/detector) > 500 → SOFT
#           SDAAL adapter (utils/**/adapters/*.md)          > 900 → SOFT
#           Critério por classe (doutrina docs/sdaal/sdaal.md §7): núcleo é contrato enxuto;
#           adapter de provider rico tem mapeamento campo-a-campo irredutível. SOFT = crescimento
#           orgânico permitido, mas o débito fica VISÍVEL/medido (não invisível).
# ===========================================================================
check_line_limits() {
  # 5a. Agentes
  while IFS= read -r -d '' agent; do
    local lines
    lines=$(wc -l < "${agent}")
    if [ "${lines}" -gt 1500 ]; then
      violation "HARD" "${agent}" "agente com ${lines} linhas (limite: 1500) — extraia para KB, skill ou sub-agente delegável (agents.md §4)"
    fi
  done < <(_find "${CLAUDE_DIR}/agents" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)

  # 5b. Comandos (exclui common/templates e common/prompts)
  while IFS= read -r -d '' cmd; do
    local lines
    lines=$(wc -l < "${cmd}")
    if [ "${lines}" -gt 800 ]; then
      violation "HARD" "${cmd}" "comando com ${lines} linhas (limite: 800) — extraia para common/templates, common/prompts, KB ou sub-comando (commands.md §5)"
    fi
  done < <(
    _find "${CLAUDE_DIR}/commands" -name "*.md" \
      ! -path "*/common/templates/*" \
      ! -path "*/common/prompts/*"   \
      -print0 2>/dev/null
  )

  # 5c. SDAAL núcleo (interface/types/factory/detector) — alvo ≤ 500 [SOFT]
  while IFS= read -r -d '' core; do
    local lines
    lines=$(wc -l < "${core}")
    if [ "${lines}" -gt 500 ]; then
      violation "SOFT" "${core}" "núcleo SDAAL com ${lines} linhas (alvo: 500) — fragmente via progressive disclosure (sdaal.md §14.5)"
    fi
  done < <(
    _find "${CLAUDE_DIR}/utils" \
      \( -name "interface.md" -o -name "types.md" -o -name "factory.md" -o -name "detector.md" \) \
      -print0 2>/dev/null
  )

  # 5d. SDAAL adapter de provider — alvo ≤ 900 [SOFT] (densidade campo-a-campo legítima)
  while IFS= read -r -d '' adapter; do
    local lines
    lines=$(wc -l < "${adapter}")
    if [ "${lines}" -gt 900 ]; then
      violation "SOFT" "${adapter}" "adapter SDAAL com ${lines} linhas (alvo: 900 — fragmentar via progressive disclosure, sdaal.md §14.5)"
    fi
  done < <(_find "${CLAUDE_DIR}/utils" -path "*/adapters/*.md" -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 6 — Filenames em .claude/ devem ser kebab-case [SOFT]
# previne: filename fora de kebab-case — inconsistência e link quebrado
#           Exceções permitidas (convenções estabelecidas):
#             • README.md  — convenção universal de documentação
#             • SKILL.md   — convenção do framework de skills
#             • *_template.md em common/templates — legado aceito pelo framework
# ===========================================================================
check_kebab_case_filenames() {
  while IFS= read -r -d '' file; do
    local base
    base=$(basename "${file}")

    # Exceções explícitas (nomes em maiúsculas ou com underscore aceitos)
    case "${base}" in
      README.md|SKILL.md) continue ;;
    esac

    # Sessões são artefatos de trabalho gitignored (nomes arbitrários do usuário: INDEX.md,
    # STATE.md, dirs datados) — não são artefatos do framework, fora do kebab-case.
    if [[ "${file}" == */sessions/* ]]; then continue; fi

    # Underscore em common/templates é aceito (legado de templates)
    if [[ "${file}" == */common/templates/* ]] && [[ "${base}" == *_* ]]; then
      continue
    fi

    # Detecta violações: letra maiúscula (exceto toda a extensão) ou espaço ou underscore
    local name_part="${base%.*}"  # remove extensão para checagem

    if grep -qE '[A-Z]| |_' <<< "${name_part}"; then
      violation "SOFT" "${file}" "filename não segue kebab-case (maiúsculas, espaço ou underscore em '${base}') — renomeie '${base}' para kebab-case"
    fi
  done < <(_find "${CLAUDE_DIR}" -name "*.md" ! -path "*/validation/fixtures/*" -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 7 — Nenhum agente pode ter name: contendo 'worker-orchestrator' [HARD]
# previne: agente com o nome do anti-padrão 'worker-orchestrator'
#           (violação arquitetural — §4.2 de architecture.md)
# ===========================================================================
check_no_worker_orchestrator_agent() {
  while IFS= read -r -d '' agent; do
    if grep -q "^name:.*worker-orchestrator" "${agent}"; then
      violation "HARD" "${agent}" "agente com name: 'worker-orchestrator' viola §4.2 da arquitetura — mova a orquestração para skill/comando (onion-orchestration / /meta:orchestrate), não para um agente"
    fi
  done < <(_find "${CLAUDE_DIR}/agents" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 52 — Todo .kg.yaml do repo passa no radar de INTEGRIDADE [HARD]
# previne: grafo com contradição estrutural vivendo no repo sem ninguém medir
#   O kg-radar.sh é o único mecanismo que reprova CONTRADIÇÃO (nó que recebe REFUTES
#   e segue status:confirmed) — e NADA o rodava por cadência. Chegava ao CI só
#   indiretamente: REGRA 43 (só grafos citados em `kg:`) e REGRA 31 (só grafos com
#   lente). Grafo não-citado e sem lente NUNCA era verificado.
#
#   ⚠ SOBREPOSIÇÃO DECLARADA com a REGRA 43 (disciplina das irmãs R30/R33 e R31/R8/R21):
#   a R43 JÁ roda `--integrity` (+ `--schema`) nos grafos que algum doc declara em `kg:`
#   — hoje **11 dos 51**. Esta regra é SUPERSET: o ganho real são os **40 grafos** que
#   ninguém cita e que, por isso, nunca eram verificados.
#   Reproduza os dois números (a 1ª redação deste docstring dizia 18/33, não-reproduzíveis
#   — corrigido na revisão de 2026-08-03; regra que nasce com número não-medido carrega o
#   defeito que ela existe para pegar):
#     grep -rhE '^kg:' --include='*.md' .claude/diary docs/analysis docs/evolution/research \
#       | sed 's/^kg:[[:space:]]*//; s/^["'"'"']//; s/["'"'"'].*$//; s/ .*//' | sort -u | wc -l
#     git ls-files '*.kg.yaml' | grep -v '/fixtures/' | wc -l
#   Threat models distintos, por isso as duas coexistem:
#     · R43 = "o grafo que ESTA MIGALHA declara é real e são?" (proveniência p/ dentro)
#     · R52 = "TODOS os grafos do repo estão sãos hoje?" (integridade do acervo)
#   Um grafo citado é checado duas vezes. É custo aceito: a R43 morre com a migalha que
#   a invoca, a R52 não depende de ninguém citar nada.
#   A convocação já existia em .claude/rules/kg-grammar.md:41 ("exit 0 obrigatório"),
#   mas é COGNITIVA: só carrega ao TOCAR um .kg.yaml, depende do ator obedecer, e não
#   pega DEGRADAÇÃO PASSIVA (um REFUTES que chega depois contradiz o alvo sem ninguém
#   editar o arquivo). Esta regra é a mesma convocação, promovida a MECÂNICA.
#   [[fix-must-become-mechanism]] Lacuna medida em 2026-08-03.
#   SEM CATRACA por medição, não por descuido: 51 grafos no escopo, 0 reprovam hoje.
#   A medição foi provada não-vazia (MUT): grafo com REFUTES sobre nó confirmed → exit 1.
#   fixtures/ fica FORA por desenho (lá vivem grafos inválidos que alimentam o selftest).
#   PONTA EXTERNA (2026-12-11, SAC-1094): a chamada ia sem `--corpus` e nunca conferia a ponta
#   externa de `external_edges` (renomear o nó citado por outro grafo passava verde). Agora o
#   corpus inteiro vai com `--corpus` e `integrity.dangling-external` é HARD; passivo medido
#   antes de endurecer: 0 em 299 grafos. No pre-commit a regra julga o índice pelo
#   `kg_gate.py --staged` (dependentes reversos incluídos); o cabeçalho do script tem o desenho.
# ===========================================================================
check_kg_radar_integrity() {
  local helper="${SCRIPT_DIR}/kg-radar-integrity.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*/kg-radar.sh|*/kg-radar-integrity.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local out sev tag path msg mode=()
  # Pre-commit (SAC-1094): o .githooks/pre-commit exporta ONION_KG_INTEGRITY_STAGED=1 e esta regra julga só o que
  # o índice carrega (kg_gate --staged + a régua da casa nos staged). CI e lint à mão: o corpus inteiro, com --corpus.
  [ "${ONION_KG_INTEGRITY_STAGED:-}" = 1 ] && mode=(--staged)
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv "${mode[@]}" 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[kg-integridade/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 55 — O `trace:` de um nó APONTA para alvo que EXISTE [HARD]
# previne: âncora declarada que não resolve — quem tenta voltar ao "porquê" cai no vazio
#   Irmã da REGRA 52 (integridade do acervo) e do bloco PROVENIÊNCIA do kg-radar.
#   A PROVENIÊNCIA cobra que a decisão APONTE para a origem; nunca que o alvo EXISTA.
#   É o behavior-over-declaration da casa virado para a própria âncora: um `trace:`
#   apontando para arquivo movido passa no gate e MENTE.
#   MEDIDO 2026-08-06 (54 grafos, 1.659 nós com trace:): 13 ponteiros mortos — 7 por
#   arquivo movido para _processed/, 4 por prefixo perdido (commands/git → engineer),
#   2 por reorganização de pasta. TODOS consertados antes desta regra entrar, e é por
#   isso que ela nasce HARD SEM BASELINE: não há passivo tolerado a carregar.
#   POR QUE SCRIPT-IRMÃO e não cláusula no kg-radar (refutação medida): (1) o escopo
#   mandado — `--freshness-tsv` — cobre 2 dos 13 casos, nasceria vendo 15% e DECLARANDO
#   cobertura; (2) o kg-radar tem ZERO acesso a filesystem, e essa pureza é o que o faz
#   rodar sob `env -i` (portabilidade medida no M3) — embutir I/O custaria a propriedade
#   para cobrir menos.
#   DESDE 2026-10-24 QUEM JULGA É O PRODUTO: o `kg_trace.py check` do kg-ssot (4.25,
#   `kg-ssot.trace/1`), que é a gramática do resolvedor da casa promovida — paridade medida na
#   main: 2.501/2.501/0. O kg-trace.sh só traduz o JSON do produto para o TSV abaixo e mantém a
#   guarda de vacuidade; sem o produto (vendor < 4.25, python3 ausente) a regra DECLARA que não
#   julgou (SOFT), nunca cala.
#   DESDE A 4.35.0 (2026-10-27) ELA SEGUE TAMBÉM O LOCATOR: o provenance.locator em JSON Pointer
#   (#/a/b) dentro do .json que a fonte do nó nomeia (integrity.trace-locator-missing|-unreadable).
#   É a parte genérica que a REGRA 111 fazia por conta própria (o token que some do JSON com o
#   arquivo presente). HARD no core, SOFT no derivado no 1º ciclo. E o rc 1 do produto sem achado
#   traduzido vira ENTRADA-QUEBRADA: antes da tradução do locator, ele saía com TSV vazio e calava.
#   DESDE A 4.37.0 (2026-10-28) ELA LÊ O `schemes` DO PRODUTO: a falha do provenance.scheme ou do
#   provenance.sha256 sai com o nó e o código (integrity.trace-sha256-mismatch, -locator-out-of-range,
#   -quote-missing), HARD no core e SOFT no derivado; o malformed, o missing_source e o unpinned do skipped
#   saem SOFT. Teto: sem --with, a fonte por URL de outro repo não é julgada aqui (skipped absolute).
#   Antes da tradução, a falha caía em ENTRADA-QUEBRADA sem nomear o nó.
#   DESDE A 4.38.0 (2026-10-28, contrato v4.18): o provenance.node_sha256 (o hash JCS do nó citado, scheme
#   kg-node) que não confere sai integrity.trace-node-sha256-mismatch com o nó, HARD no core e SOFT no
#   derivado, com a cura própria (o digest do produto); o not_canonical do skipped sai no aviso SOFT.
# ===========================================================================
check_kg_trace_resolve() {
  local helper="${SCRIPT_DIR}/kg-trace.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*.kg.json|*.json|*/kg-trace.sh) : ;;   # .json: o alvo do locator (o token que sai do arquivo)
      *) return 0 ;;
    esac
  fi
  local out g nid ntype target verdict rc=0 err
  err="$(mktemp)"
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${err}")" || rc=$?
  if [ "${rc}" -eq 2 ]; then
    # Sem o juiz não há veredito — e calar seria declarar verde. O rc 2 do helper é "produto ausente".
    violation "SOFT" "${SCRIPT_DIR}/kg-trace.sh" \
      "REGRA 55 (O \`trace:\` de um nó APONTA para alvo que EXISTE): [trace-resolve/NAO-JULGOU] o juiz é o kg_trace.py do vendor kg-ssot >= 4.25, e ele não rodou — ESTA REGRA NÃO VERIFICOU os traces. $(head -c 200 "${err}" | tr '\n' ' ')"
    rm -f "${err}"; return
  fi
  rm -f "${err}"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r g nid ntype target verdict; do
    [ -n "${nid}" ] || continue
    case "${verdict}" in
      VACUIDADE)
        # Não é um nó com âncora quebrada — é o leitor que não leu NADA. Mensagem própria.
        violation "HARD" "${SCRIPT_DIR}/kg-trace.sh" \
          "[trace-resolve/VACUIDADE] existe \`trace:\` no corpus e o juiz não leu NADA — nem julgável, nem excluído. A guarda está cega: ela reportaria verde sem verificar coisa alguma (detalhe: bash .claude/validation/kg-trace.sh)"
        continue ;;
      ENTRADA-QUEBRADA|ILEGIVEL)
        violation "HARD" "${REPO_ROOT}/${g}" \
          "[trace-resolve/${verdict}] o kg_trace.py não leu ${g} ${target} — sem leitura não há veredito (detalhe: bash .claude/validation/kg-trace.sh)"
        continue ;;
      LOCATOR-MISSING|LOCATOR-ILEGIVEL)
        # kg-ssot 4.35.0: o provenance.locator em JSON Pointer não resolve dentro do .json (o token que sumiu do
        # arquivo de tokens, que até aqui só a REGRA 111 via). HARD no core; SOFT no derivado, no 1º ciclo, como
        # a REGRA 111 era (os briefs e tokens dos adotantes ainda migram para grafo).
        local _lsev="HARD" _lwhy; [ "${IS_DERIVED}" -eq 1 ] && _lsev="SOFT"
        # o produto dá LOCATOR_MISSING também quando o ARQUIVO da fonte sumiu (achado 7 da passada adversarial)
        if [ "${verdict}" = LOCATOR-ILEGIVEL ]; then _lwhy="o JSON não se lê (integrity.trace-locator-unreadable)"
        elif [ -e "${REPO_ROOT}/${target%%#*}" ]; then _lwhy="a chave saiu do JSON? cite o ponteiro vivo (integrity.trace-locator-missing)"
        else _lwhy="o arquivo da fonte ${target%%#*} não existe (integrity.trace-locator-missing)"; fi
        violation "${_lsev}" "${REPO_ROOT}/${g}" \
          "REGRA 55 (O \`trace:\` de um nó APONTA para alvo que EXISTE): [trace-resolve/${verdict}] ${nid}: o provenance.locator não resolve em '${target}' — ${_lwhy} (detalhe: bash .claude/validation/kg-trace.sh)"
        continue ;;
      SCHEME-FALHA:*)
        # kg-ssot 4.37.0 (contrato v4.17): a fonte lida pelo provenance.scheme não tem o que o locator aponta, ou o
        # provenance.sha256 não confere com os bytes dela. HARD no core; SOFT no derivado, como o locator.
        # kg-ssot 4.38.0 (contrato v4.18): o provenance.node_sha256 é o hash do NÓ citado (JCS), não do arquivo, e a
        # cura é outra: reler o nó e regravar o hash pelo digest do produto (nunca o sha256 do arquivo).
        local _ssev="HARD" _scura; [ "${IS_DERIVED:-0}" -eq 1 ] && _ssev="SOFT"
        _scura="a fonte mudou ou o locator saiu dela: releia a fonte e regrave o sha256 e o locator"
        [ "${verdict}" != SCHEME-FALHA:integrity.trace-node-sha256-mismatch ] || _scura="o nó citado mudou: releia o nó e regrave o node_sha256 com python3 -I -B ${KGSSOT_TOOLS_REL:-vendor/kg-ssot/tools}/kg_trace.py digest <arquivo>#<id> (nó de outro repo: o digest lê a árvore, então rode-o sobre o arquivo do commit fixado no source)"  # a cura do node_sha256
        violation "${_ssev}" "${REPO_ROOT}/${g}" \
          "REGRA 55 (O \`trace:\` de um nó APONTA para alvo que EXISTE): [trace-resolve/SCHEME] ${nid}: a fonte não sustenta o que o nó declara em '${target}' — ${verdict#SCHEME-FALHA:} (${_scura}; detalhe: bash .claude/validation/kg-trace.sh)"
        continue ;;
      SCHEME-AVISO)
        violation "SOFT" "${SCRIPT_DIR}/kg-trace.sh" \
          "REGRA 55 (O \`trace:\` de um nó APONTA para alvo que EXISTE): [trace-resolve/SCHEME-AVISO] provenance.scheme ou sha256 declarados e NÃO julgados ${target} — malformed é scheme, locator ou hash fora da forma, missing_source é a fonte que não está no repo, unpinned é URL sem commit fixado lida pelo --with, not_canonical é o nó citado pelo node_sha256 que se repete ou não tem forma JCS (detalhe: bash .claude/validation/kg-trace.sh)"
        continue ;;
    esac
    violation "HARD" "${REPO_ROOT}/${g}" \
      "[trace-resolve/${verdict}] ${nid} (${ntype}): \`trace:\` aponta para '${target}', que não existe — arquivo movido/renomeado? cite o caminho real (detalhe: bash .claude/validation/kg-trace.sh)"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 56 — PR aberto carrega RESÍDUO da passada adversarial [HARD]
# previne: trabalho proposto sem revisão semântica — e sem forma de saber que não houve
#   Irmã da REGRA 55 na forma (feeder determinístico + TSV), mas de outra natureza: as
#   demais regras julgam ARTEFATO; esta julga se o PROCESSO deixou rastro.
#   ORIGEM (dano medido 2026-08-06): 8 erros num dia, 6 achados por revisão adversarial
#   rodada À MÃO — e a passada só rodou porque o maestro perguntou. Em 2026-08-02 o mesmo
#   já fora medido (15 auto-correções, 8 pelo gatilho social, "nenhuma por auto-revisão").
#   Nomear não curou; a cura que a casa provou funcionar é RESÍDUO MATERIAL, auditado por
#   terceiro e desacoplado do ator — não "prestar mais atenção". [[fix-must-become-mechanism]]
#   O QUE ELA NÃO FAZ: não julga a QUALIDADE da revisão (nenhum script sabe se um achado é
#   bom). Exige o resíduo e amarra-o ao diff por sha256 — mudou o código depois de revisar,
#   o artefato caduca. É o mesmo limite honesto do frescor: o GATE cria a cadência, o WORKER
#   testa a verdade.
#   ESCOPO — só com PR ABERTO. Exigir a cada commit intermediário travaria o ciclo, e
#   falso-positivo TRAVANTE é o modo de falha medido desta casa. Trabalho em curso ≠ proposto.
#   ISENÇÕES, contadas e de vocabulário fechado: branch default · sem PR · sem `gh` (a guarda
#   declara que não sabe, em vez de passar em silêncio) · PR que edita o próprio onion-review.yml.
#   TETO DECLARADO: este repo não tem branch protection (403) — NADA impede um merge. O que
#   esta regra torna impossível não é mergear errado, é mergear SEM SABER.
#   Toda a lógica vive em review-artifact-check.sh.
# ===========================================================================
check_review_artifact() {
  local helper="${SCRIPT_DIR}/review-artifact-check.sh"
  [ -f "${helper}" ] || return 0
  [ -n "${ONLY_PATH}" ] && return 0        # é regra de PR, não de arquivo
  local out sev tag path msg
  # HELPER MORTO != HELPER LIMPO. `2>/dev/null || true` + `[ -n "$out" ] || return 0` descartava
  # stderr E exit code: como o modo tsv nao imprime nada quando esta tudo certo, saida vazia
  # significava ao mesmo tempo "verde" e "explodiu" — e toda a engenharia de ISENCAO/VACUIDADE do
  # helper morria na fronteira. rc>=2 e erro de execucao (uso/arquivo), nao veredito.
  # Elenxo 2026-08-07. Aplicado nos DOIS consumidores de propósito: um so seria one-off.
  local rc=0 errf; errf="$(mktemp)"
  out="$(bash "${helper}" "${REPO_ROOT}" --format=tsv 2>"${errf}")" || rc=$?
  if [ "${rc}" -ge 2 ]; then
    violation "HARD" "${helper}" "[review-artifact/NAO-EXECUTOU] o helper saiu com rc=${rc} — isto e erro de EXECUCAO, nao veredito. stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
    rm -f "${errf}"; return 0
  fi
  rm -f "${errf}"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[review-artifact/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 59 — Modo que a produção consome é exercitado pela bancada [HARD]
# previne: guarda que roda no gate por um caminho que nenhum teste percorreu — o modo consumido
#   diverge em silêncio e o falso-verde aparece só no adotante.
#   ORIGEM (o instrumento se provou ANTES de virar regra, e provou contra MIM): o
#   `consumed-mode-check.sh` existia desde 2026-08 e estava DESLIGADO, com o plano deste ciclo
#   mandando "apagar, não ligar". Rodá-lo REFUTOU o próprio plano por execução: 31 pares de
#   produção, 5 sem teste, todos nomeados. E um deles era `kg-backlog-check.sh [--format tsv]`
#   — o modo que o LINT consome do script mergeado na véspera (REGRA 58), enquanto a bancada
#   chamava o helper SEM a flag. O caminho que de fato barra o merge nunca fora exercitado.
#   ORDEM DELIBERADA, escrita no grafo antes de começar e cumprida: dar `--selftest` ao
#   detector → escrever o bloco dele na bancada → fechar os 5 modos → SÓ ENTÃO o wire-in.
#   Ligar antes seria acender uma guarda que nunca se provou, e o CI reprovaria de cara por
#   dívida pré-existente em vez de por regressão.
#   O detector se prova em 4 casos (modo coberto → silêncio · descoberto → acusa nomeando
#   script E flag · mesmo script com flag diferente ainda acusa · fonte ausente → exit 2).
#   O PAR (script, flags) é a unidade, não o script: distinguir `--markdown` de `(sem-flag)`
#   é o valor inteiro do instrumento.
#   SUPRESSÃO CONTADA, nunca silenciosa: flag vinda de variável e modo coberto por delegação
#   saem no rodapé como "fora de julgamento", com número.
#   Toda a lógica vive em consumed-mode-check.sh.
# ===========================================================================
check_consumed_modes() {
  local helper="${SCRIPT_DIR}/consumed-mode-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in */lint-artifacts.sh|*/lint-selftest.sh|*/consumed-mode-check.sh) : ;; *) return 0 ;; esac
  fi
  local out rc errf
  rc=0; errf="$(mktemp)"
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${errf}")" || rc=$?
  if [ "${rc}" -ge 2 ]; then
    violation "HARD" "${helper}" "[modo-consumido/NAO-EXECUTOU] o helper saiu com rc=${rc} — erro de EXECUCAO, nao veredito. stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
    rm -f "${errf}"; return 0
  fi
  # ⚠️ rc=1 COM STDOUT VAZIO E CONTRADICAO, nao conformidade. O contrato diz "1 = ha modo sem teste",
  # e nesse caso o helper TEM de nomear pelo menos um. Vazio significa que ele morreu no meio — o
  # `set -e` dele tambem sai 1 (tmp sem permissao de escrita, por exemplo), e a saida some junto.
  # Sem esta checagem o wire-in itera sobre nada e o lint passa: e a mesma familia do fail-open de
  # 2026-08-06 (guarda que testa o modo errado), reproduzida na fronteira do consumidor.
  if [ "${rc}" -eq 1 ] && [ -z "${out}" ]; then
    violation "HARD" "${helper}" "[modo-consumido/CONTRADICAO] o helper saiu 1 (=ha modo sem teste) e NAO nomeou nenhum — morreu no meio? stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
    rm -f "${errf}"; return 0
  fi
  rm -f "${errf}"
  # process substitution: `printf | while` rodaria o laco em SUBSHELL e o incremento de
  # HARD_COUNT morreria com ele — fail-open medido na REGRA 58, um dia antes desta.
  while IFS=$'\t' read -r sev tag path msg; do
    [ "${sev}" = "HARD" ] || continue
    violation "HARD" "${path}" "[modo-consumido/${tag}] ${msg}"
  done < <(printf '%s\n' "${out}")
}

# ===========================================================================
# REGRA 60 — Identificador de código em INGLÊS [HARD]
# previne: identificador em pt-BR entrando no código sem que nenhuma guarda mecânica o veja.
#   ⚠️ A 1ª LINHA do `previne:` é a ÚNICA que o rules-registry projeta em lint-rules.md — se ela
#   não fechar a oração, a regra é publicada TRUNCADA. Aconteceu aqui: a versão anterior quebrava
#   em "...só um revisor humano (ou LLM) o" e a tabela saía com a frase pela metade. O docstring da
#   REGRA 57 já avisa disso, no mesmo arquivo, e eu repeti mesmo assim.
#   O que a linha cortada dizia, e que fica no corpo: só um revisor humano (ou LLM) pegaria, e o
#   gatilho social não se repete sozinho.
#   ORIGEM (dano medido, não incômodo estético): o revisor de CI apontou esta classe em SEIS PRs
#   de uma única sessão (#559, #562, #563, #565, #566 e um rename interno). Cada vez eu
#   renomeei e cada vez voltou, porque a cura era disciplina. Esta casa já mediu que o gatilho
#   eficaz de correção é SOCIAL — logo "vou prestar mais atenção" é cura nula.
#   [[fix-must-become-mechanism]]
#   O DESENHO FOI DECIDIDO POR MEDIÇÃO (PR #568), antes de existir uma linha de código:
#   casando identificador INTEIRO, só 3 de 636 casavam — cobertura baixa demais, porque os
#   achados reais eram COMPOSTOS (`semAspas`, `_lib_ao_lado`, `_dep_faltando`). Por SEGMENTO
#   (split `_` + fronteira camelCase) contra lista SEM HOMÓGRAFO, pega 10 dos 12 históricos com
#   ZERO falsos nos substitutos em inglês.
#   NASCE COM BASELINE, como a REGRA 49 e a REGRA 45: 6 residuais anteriores à sessão ficam
#   SOFT e ocorrência NOVA é HARD. Nascer HARD sobre dívida velha é como se ensina a desligar
#   um gate — o CI reprovaria de cara por passado, não por regressão.
#   SÓ IDENTIFICADOR, NUNCA COMENTÁRIO NEM STRING: a doutrina é código em inglês, PROSA EM
#   pt-BR. Uma varredura minha à mão já errou assim no #565, acusando 48 "sobras" que eram
#   todas comentário — grep que não distingue os dois esconde o verdadeiro no meio do falso.
#   TETO DECLARADO: abreviação não é palavra (`arq`, `donenu` escapam), e identificador dentro
#   de programa awk embutido em string não é lido.
#   Toda a lógica vive em identifier-language-check.sh.
# ===========================================================================
check_identifier_language() {
  local helper="${SCRIPT_DIR}/identifier-language-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in *.sh) : ;; *) return 0 ;; esac
  fi
  local out rc errf
  rc=0; errf="$(mktemp)"
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${errf}")" || rc=$?
  if [ "${rc}" -ge 2 ]; then
    violation "HARD" "${helper}" "[idioma/NAO-EXECUTOU] o helper saiu com rc=${rc} — erro de EXECUCAO, nao veredito. stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
    rm -f "${errf}"; return 0
  fi
  # rc=1 com stdout VAZIO e contradicao, nao conformidade — mesma fronteira que a REGRA 59 aprendeu.
  if [ "${rc}" -eq 1 ] && [ -z "${out}" ]; then
    violation "HARD" "${helper}" "[idioma/CONTRADICAO] o helper saiu 1 (=ha violacao) e NAO nomeou nenhuma — morreu no meio? stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
    rm -f "${errf}"; return 0
  fi
  rm -f "${errf}"
  # process substitution: `printf | while` mataria o incremento de HARD_COUNT no subshell.
  while IFS=$'\t' read -r sev tag path msg; do
    [ "${sev}" = "HARD" ] || continue
    violation "HARD" "${path}" "[idioma/${tag}] ${msg}"
  done < <(printf '%s\n' "${out}")
}

# ===========================================================================
# REGRA 58 — O backlog cumpre as promessas do próprio `meta:` [HARD]
# previne: backlog que promete teto e carimbo no cabeçalho e não cobra nenhum dos dois — inchando
#   até virar cemitério, ou declarando `done` sem medição, sem nada acusar.
#   ORIGEM (achado por passada adversarial, 2026-08-08): o `meta:` de `fios-abertos.kg.yaml`
#   promete, em letra grande, TETO DE 20 NÓS, "onda nova exige onda COLHIDA" e "QUEM NÃO
#   CONSEGUE CARIMBAR NÃO PODE DECLARAR FEITO". As três eram DISCIPLINA. É
#   `fix-must-become-mechanism` violado dentro do arquivo que nomeia a doutrina — e esta casa
#   já mediu que o gatilho eficaz de correção é social, logo disciplina não se repete sozinha.
#   POR QUE A REGRA 49 NÃO ALCANÇA: o backlog nasce todo `plane: DEV`, de propósito, para não
#   poluir o baseline com nós que afirmam sobre TRABALHO e não sobre produção. A R49 só olha
#   `plane: PROD`. O efeito colateral, não previsto quando se escolheu DEV, é que declarar
#   `done` ali sai DE GRAÇA. Esta regra fecha exatamente essa fresta.
#   O TETO É LIDO DO ARQUIVO, nunca hardcoded: um número no script e outro no `meta:` seria a
#   mesma classe de `declarado != verificado` que este gate existe para fechar — e a casa
#   acabou de ver a tabela de doutrina da catraca divergir do código por um PR inteiro.
#   FAIL-LOUD: `meta:` sem TETO declarado é HARD `SEM-TETO`, não silêncio. Guarda que não sabe
#   o que cobrar jamais afirma conformidade (P0 da REGRA 30).
#   ESCOPO FECHADO: só julga grafos que declaram TETO no `meta:` — hoje um. Repo sem nenhum
#   simplesmente não é julgado, que é a lição do `kg-trace-resolve` (varreu tudo e acusou 11
#   falsos no 1º adotante: "o CORE É O PIOR ORÁCULO DO QUE VIAJA").
#   Toda a lógica vive em kg-backlog-check.sh.
# ===========================================================================
check_kg_backlog() {
  local helper="${SCRIPT_DIR}/kg-backlog-check.sh"
  [ -f "${helper}" ] || return 0
  local kg out rc errf
  while IFS= read -r kg; do
    [ -n "${kg}" ] || continue
    # ⚠️ O ESCOPO NÃO PODE SER O PRÓPRIO PREDICADO QUE A GUARDA JULGA — e a 1ª versão era.
    # Ela escopava por `grep TETO`, exatamente o que a classe `SEM-TETO` existe para acusar. Duas
    # consequências MEDIDAS por passada adversarial, e as duas são fail-open:
    #   · apagar ou reflowar UMA linha de comentário DESLIGAVA a regra inteira, em silêncio e verde
    #     — o fail-loud `SEM-TETO` era INALCANÇÁVEL pelo gate (só o helper isolado o via);
    #   · e o escopo VIAJAVA: um grafo de adotante com "TETO: 3 Nós" num comentário qualquer entrava
    #     no julgamento e era acusado. É a lição do `kg-trace-resolve` (11 falsos no 1º adotante),
    #     repetida no PR que a cita no próprio docstring.
    # Agora o opt-in é um marcador PRÓPRIO, independente do que se julga: quem opta permanece no
    # escopo mesmo tendo perdido o teto, e é assim que o fail-loud chega ao gate.
    grep -qE '^[[:space:]]*#[[:space:]]*kg-backlog-guard:[[:space:]]*on\b' "${kg}" || continue
    if [ -n "${ONLY_PATH}" ]; then
      case "${ONLY_PATH}" in "${kg}"|*/kg-backlog-check.sh) : ;; *) continue ;; esac
    fi
    # rc>=2 e erro de EXECUCAO, nao veredito — mesma fronteira que o kg-selo aprendeu por Elenxo.
    rc=0; errf="$(mktemp)"
    out="$(bash "${helper}" "${kg}" --format tsv 2>"${errf}")" || rc=$?
    if [ "${rc}" -ge 2 ]; then
      violation "HARD" "${helper}" "[kg-backlog/NAO-EXECUTOU] o helper saiu com rc=${rc} — erro de EXECUCAO, nao veredito. stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
      rm -f "${errf}"; continue
    fi
    rm -f "${errf}"
    # ⚠️ PROCESS SUBSTITUTION, NUNCA `printf | while` — e isto e um fail-open MEDIDO, cometido na 1a
    # versao desta propria regra. `violation()` incrementa `HARD_COUNT`/`TOTAL_COUNT` no shell PAI;
    # `cmd | while` roda o laco em SUBSHELL e o incremento MORRE com ele. O efeito e o pior possivel:
    # a linha `VIOLATION:` sai na tela, o humano ve a acusacao, e o lint FECHA COM EXIT 0.
    # Medido: `printf "HARD\t..." | while read; do violation; done` deixa HARD_COUNT=0 no pai.
    # Guarda que acusa e nao conta e pior que guarda ausente — ela produz a APARENCIA de rigor.
    while IFS=$'\t' read -r sev tag path msg; do
      [ "${sev}" = "HARD" ] || continue
      violation "HARD" "${path}" "[kg-backlog/${tag}] ${msg}"
    done < <(printf '%s\n' "${out}")
  done < <(find "${REPO_ROOT}/docs" -name '*.kg.yaml' -type f 2>/dev/null | sort)
}

# ===========================================================================
# REGRA 57 — O veredito do run está SELADO no grafo que ele julgou [HARD]
# previne: run que mede e não sela — a SSOT segue afirmando o que a medição já derrubou
#   O radar sai exit 0 nesses casos porque valida o grafo contra SI MESMO, nunca contra o
#   veredito que o run produziu. (A 1ª linha do `previne:` é a ÚNICA que o rules-registry
#   projeta em lint-rules.md — se ela não fechar a oração, a regra é publicada truncada.)
#   ORIGEM (gatilho MEDIDO, não vontade): o falsificador do nó C_ANCORA_SOLTA_79PCT exigia
#   medir antes de mecanizar — "a medição decide, não a vontade". Ela veio ao contrário do
#   que o autor supunha. O selo do M8 foi aplicado À MÃO DUAS VEZES e ficou defeituoso NAS
#   DUAS: em 2026-08-06 (#552) escreveu-se `verified_at` sem status, e a SSOT seguiu
#   afirmando `whatsapp-sender VIVO` por 12h depois de a medição não achar o serviço; em
#   2026-08-07 (#555) corrigiu-se o status e ficaram 2 dos 4 DRIFTED sem a reconciliação
#   que a tabela do Passo 4 manda. Radar exit 0 nas três vezes. [[fix-must-become-mechanism]]
#   TESTE DE ACEITE, declarado ANTES de escrever o helper e cumprido: contra `964ab1c` acusa
#   9/9 (os 9 ids do ledger, 0 a mais e 0 a menos); contra `main` pós-#555 acusa exatamente 2
#   (D_whatsapp_dual_waha_default, D_structured_plan_and_doctrine).
#   O QUE ELA NÃO COBRA: `status: drifted` para veredito DRIFTED. A doutrina de 2026-08-07
#   (kg-freshness.md) diz que um DRIFTED já reconciliado deixa o nó `confirmed` — "a memória
#   do veredito vive na ARESTA, não no status". Cobrar o status daria falso-positivo em 2 dos
#   4 casos reais e contradiria a própria emenda.
#   ESCOPO FECHADO, e é o que autoriza HARD com N=1: só julga run que DECLARA `ledger:` no
#   frontmatter da SYNTHESIS. Repo sem nenhum (o adotante que nunca rodou /meta:kg-freshness)
#   emite ISENÇÃO CONTADA. É a lição do vexame escrito no kg-trace-resolve.sh (removido em 2026-10-24): aquela regra
#   varria TODOS os grafos e acusou 11 falsos no 1º adotante — "o CORE É O PIOR ORÁCULO DO QUE
#   VIAJA". Aqui a superfície é fechada e conhecida.
#   TETO DECLARADO: julga se o veredito virou ESCRITA no grafo, nunca se a medição estava
#   certa — isso é trabalho de worker, não de gate.
#   Toda a lógica vive em kg-seal-check.sh.
# ===========================================================================
check_kg_seal() {
  local helper="${SCRIPT_DIR}/kg-seal-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*SYNTHESIS.md|*ledger-por-item.tsv|*/kg-seal-check.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local out sev tag path msg
  # HELPER MORTO != HELPER LIMPO. `2>/dev/null || true` + `[ -n "$out" ] || return 0` descartava
  # stderr E exit code: como o modo tsv nao imprime nada quando esta tudo certo, saida vazia
  # significava ao mesmo tempo "verde" e "explodiu" — e toda a engenharia de ISENCAO/VACUIDADE do
  # helper morria na fronteira. rc>=2 e erro de execucao (uso/arquivo), nao veredito.
  # Elenxo 2026-08-07. Aplicado nos DOIS consumidores de propósito: um so seria one-off.
  local rc=0 errf; errf="$(mktemp)"
  out="$(bash "${helper}" "${REPO_ROOT}" --format=tsv 2>"${errf}")" || rc=$?
  if [ "${rc}" -ge 2 ]; then
    violation "HARD" "${helper}" "[kg-selo/NAO-EXECUTOU] o helper saiu com rc=${rc} — isto e erro de EXECUCAO, nao veredito. stderr: $(head -c 300 "${errf}" | tr '\n' ' ')"
    rm -f "${errf}"; return 0
  fi
  rm -f "${errf}"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[kg-selo/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 51 — Agentes branch-* documentam a distinção vs o par geral [SOFT]
# previne: par de agentes com overlap invisível — dispatcher que roteia por description não escolhe
#   Um agente DIFF-SCOPED (branch-code-reviewer, branch-metaspec-checker, ...)
#   tem um par de escopo geral (@code-reviewer, @metaspec-gate-keeper, ...). A
#   'description' É o contrato de roteamento que um dispatcher lê — sem cláusula
#   de distinção ('Diferença vs' / 'DIFF-SCOPED'), o roteamento por description
#   não sabe escolher (par com overlap real invisível). Guard nascido do achado
#   D2 do evolve 2026-07-17 (description-como-contrato-de-roteamento).
# ===========================================================================
check_branch_agent_distinction() {
  while IFS= read -r -d '' agent; do
    if grep -qE "^name:[[:space:]]*branch-" "${agent}"; then
      if ! grep -qiE 'Diferença vs|DIFF-SCOPED' "${agent}"; then
        violation "SOFT" "${agent}" "agente branch-* sem cláusula de distinção ('Diferença vs'/'DIFF-SCOPED') — contrato de roteamento por description incompleto (achado D2, evolve 2026-07-17) — adicione na description uma frase 'Diferença vs @<par-geral>'"
      fi
    fi
  done < <(_find "${CLAUDE_DIR}/agents" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 53 — Regra path-scoped declara `paths:` que casa algo real [HARD]
# previne: regra em .claude/rules/ que nunca carrega — instrução que o modelo jamais vê
#   `.claude/rules/*.md` são regras COGNITIVAS: o harness as injeta no contexto quando
#   o arquivo tocado casa o glob de `paths:`. Sem `paths:`, ou com um glob que não casa
#   NADA no repo, a regra existe no disco e nunca chega ao modelo — e a ausência é
#   silenciosa (ninguém percebe uma instrução que não apareceu).
#   Lacuna medida em 2026-08-03: `grep 'claude/rules' lint-artifacts.sh` → ZERO. Era a
#   única superfície de .claude/ sem guarda nenhuma, num diretório que estreou 2026-08-02.
#   É a mesma classe da guarda-verde-vazia que a própria kg-grammar.md nasceu para evitar
#   (grep de `type: REFUTES` que devolve zero) — só que aplicada ao continente, não ao conteúdo.
#   [[fix-must-become-mechanism]]
# ===========================================================================
# Um glob de `paths:` casa algo REAL?
# Preferimos o índice do git (rastreado = o que a rede de fato vê). Mas o sandbox do
# lint-selftest é uma CÓPIA sem `.git` — ali `git ls-files` falha e TODO glob pareceria
# morto, reprovando até a fixture `good`. Falso-positivo medido no dogfood, 2026-08-03:
# a guarda acusaria a si mesma no próprio auto-teste. Fora de repo git, cai para `find`.
_glob_literal_prefix() { # $1=glob → maior prefixo SEM curinga ('' se o glob já começa com um)
  local g="$1" acc="" seg
  # `set -f` NÃO é zelo: a expansão sem aspas abaixo sofre PATHNAME EXPANSION, e o argumento é
  # literalmente um glob — sem isto, `docs/evolution/research/**` viraria a lista de arquivos do cwd.
  local _noglob=1; case "$-" in *f*) _noglob=0 ;; esac
  set -f
  local IFS=/
  for seg in ${g}; do
    case "${seg}" in *'*'*|*'?'*|*'['*) break ;; esac
    [ -n "${seg}" ] || continue
    acc="${acc:+${acc}/}${seg}"
  done
  [ "${_noglob}" -eq 1 ] && set +f
  printf '%s' "${acc}"
}

# As raízes que o TRANSPORTE declara viajar — SSOT única (`vendor-manifest.sh --emit-scrub-roots`),
# nunca uma lista repetida aqui. FAIL-CLOSED: manifesto ausente/vazio devolve vazio, e quem consulta
# trata isso como "não sei" — ou seja, NÃO concede isenção nenhuma.
_traveling_surface() {
  [ -n "${_SURF_TRAVELS_CACHE:-}" ] && { printf '%s' "${_SURF_TRAVELS_CACHE}"; return 0; }
  local mf="${CLAUDE_DIR}/utils/adopt/vendor-manifest.sh"
  if [ -f "${mf}" ]; then
    _SURF_TRAVELS_CACHE="$(bash "${mf}" --emit-scrub-roots 2>/dev/null)" || _SURF_TRAVELS_CACHE=""
  else
    _SURF_TRAVELS_CACHE=""
  fi
  printf '%s' "${_SURF_TRAVELS_CACHE}"
}

# Verdadeiro quando NENHUM glob desta regra aponta para superfície que viaja — isto é, o objeto da
# regra é core-only e, num alvo, ela é estruturalmente incapaz de casar. No papel `source` a árvore é
# completa: ali a mesma ausência continua HARD (é regra morta de verdade, não falta de objeto).
_rule_without_object_for_role() { # $1=globs (um por linha)
  [ "$(_role)" = "source" ] && return 1
  local surf g prefix r inside=0
  surf="$(_traveling_surface)"
  [ -n "${surf}" ] || return 1          # fail-closed: sem SSOT do transporte, não se concede isenção
  while IFS= read -r g; do
    [ -n "${g}" ] || continue
    prefix="$(_glob_literal_prefix "${g}")"
    [ -n "${prefix}" ] || return 1      # glob que começa em curinga varre o repo todo: tem objeto aqui
    while IFS= read -r r; do
      [ -n "${r}" ] || continue
      case "${prefix}/" in "${r}/"*) inside=1; break ;; esac
    done <<< "${surf}"
    [ "${inside}" -eq 1 ] && return 1   # ao menos um glob mira superfície que viaja → cobrança válida
  done <<< "$1"
  return 0
}

# ── EXPANSOR DE BRACES, recursivo, usado pelos DOIS ramos de `_rule_glob_matches` ───────────
# ⚠️ A 1a versão expandia UM nível e deixava de fora braces aninhadas e com `/` dentro, "para não
#    virar fail-open". A sonda contra o binário (2026-09-29) REFUTOU a fronteira: o harness carrega
#    `docs/x/{a,{b,d}}/**` E `docs/x/{a/f.md,b/c/g.md}` — as duas formas são legítimas, e reprová-las
#    era FALSO POSITIVO em lente viva, o mesmo defeito que esta leva veio curar. Eu havia declarado um
#    teto sem medir se havia algo atrás dele.
#    E o fail-open que eu temia NÃO vem da recursão: vem de tratar "tem braces" como "casa". A fixture
#    `bad-brace-dead` (alternativas em que NENHUMA casa ⇒ ACUSA) é o mutante que prova a diferença.
# Imprime uma alternativa por linha; sem braces, imprime o próprio glob.
_expand_braces() { # $1=glob
  local g="$1" pre mid post depth i ch out rest
  case "${g}" in *'{'*'}'*) : ;; *) printf '%s\n' "${g}"; return 0 ;; esac
  # acha o PRIMEIRO `{` e o `}` que o FECHA, contando profundidade — é o que torna o aninhamento certo
  pre="${g%%\{*}"; rest="${g#*\{}"; depth=1; mid=""; post=""
  for (( i=0; i<${#rest}; i++ )); do
    ch="${rest:i:1}"
    case "${ch}" in
      '{') depth=$((depth+1)) ;;
      '}') depth=$((depth-1)); [ "${depth}" -eq 0 ] && { post="${rest:i+1}"; break; } ;;
    esac
    mid="${mid}${ch}"
  done
  [ "${depth}" -eq 0 ] || { printf '%s\n' "${g}"; return 0; }   # brace não fechada: literal, não chuta
  # divide `mid` nas vírgulas de NÍVEL ZERO (vírgula dentro de brace aninhada pertence a ela)
  depth=0; out=""
  for (( i=0; i<${#mid}; i++ )); do
    ch="${mid:i:1}"
    case "${ch}" in
      '{') depth=$((depth+1)); out="${out}${ch}" ;;
      '}') depth=$((depth-1)); out="${out}${ch}" ;;
      ',') if [ "${depth}" -eq 0 ]; then _expand_braces "${pre}${out}${post}"; out=""; else out="${out}${ch}"; fi ;;
      *)   out="${out}${ch}" ;;
    esac
  done
  _expand_braces "${pre}${out}${post}"
}

_rule_glob_matches() { # $1=glob
  local g="$1" pat _ls _depth
  if git -C "${REPO_ROOT}" rev-parse --git-dir >/dev/null 2>&1; then
    # ⚠️ SEM PIPE, e a razão é um HARD ESPÚRIO que só o CI produziu (2026-09-14, PR #827):
    # a forma anterior era `git ls-files -- "$g" | grep -q .`. Sob `set -euo pipefail` (l.74) isso
    # é uma CORRIDA: `grep -q` sai no PRIMEIRO casamento, e o `git ls-files` que ainda tem bytes a
    # escrever leva EPIPE e sai 141 — o `pipefail` propaga o 141, o `&&` não dispara, e a regra
    # viva é acusada de morta. `docs/evolution/research/**` casa 139 arquivos (10 KB, várias
    # chamadas de `write`), então a janela existe; numa máquina ociosa o git termina antes de o
    # grep sequer rodar (medido: 0 falhas em 200 tentativas locais) e num runner de 2 núcleos sob
    # carga, não. É a classe [[pipefail-epipe-early-closer-class]], e o modo de falha é o pior
    # possível: verde no dev, vermelho no CI, sobre um arquivo que ninguém tocou.
    # Capturar em variável não tem leitor que feche cedo — 10 KB de caminho é barato.
    # ⚠️ `:(glob)` É A SEMÂNTICA DO HARNESS, e o pathspec NU não era — medido contra o binário em
    #    2026-09-29 com lentes-sonda e o log `instructions-loaded.jsonl`:
    #      · no harness o `*` NÃO cruza `/` (sonda carregou em `raso.kg.yaml`, NÃO em `nivel/fundo`)
    #      · no pathspec NU do git ele CRUZA: `docs/*.md` devolve 1074 hits, 1072 deles PROFUNDOS
    #    Efeito do que havia antes: lente MORTA (um `*` que só casaria em subdiretório) era
    #    ABSOLVIDA — fail-open silencioso, o pior formato. `:(glob)` corrige exato: o mesmo
    #    `docs/*.md` cai para 2 hits, zero profundos, e `**` segue cruzando nos dois. Sem
    #    dependência nova, sem lista de casos, e o fallback de sufixo abaixo continua valendo.
    # ⚠️ BRACES: o harness EXPANDE `{a,b}` e o git NÃO reconhece, nem com `:(glob)` (medido: 0 hits
    #    nas duas formas). Efeito: lente VIVA acusada de morta — falso positivo HARD. Por isso a
    #    expansão acontece AQUI, antes de consultar o git, e o casamento é por QUALQUER alternativa,
    #    que é o que o harness faz. A expansão é de UM nível e só de `{…}` sem `/` dentro: braces
    #    aninhadas ou com barra ficam de fora e seguem pelo caminho literal — inflar o casamento
    #    seria trocar um falso positivo por um fail-open, e o teto fica declarado em vez de chutado.
    local _alts _a
    _alts="$(_expand_braces "${g}")"
    while IFS= read -r _a; do
      [ -n "${_a}" ] || continue
      # SEM PIPE (ver a nota de EPIPE acima): capturar em variável não tem leitor que feche cedo.
      _ls="$(git -C "${REPO_ROOT}" ls-files -- ":(glob)${_a}")" || _ls=""
      [ -n "${_ls}" ] && return 0
      # o harness escreve '**/x'; o pathspec do git resolve o mesmo com o sufixo puro
      _ls="$(git -C "${REPO_ROOT}" ls-files -- ":(glob)${_a#\*\*/}")" || _ls=""
      [ -n "${_ls}" ] && return 0
    done <<< "${_alts}"
    return 1
  fi
  # ⚠️ RAMO NÃO-GIT — e ele MENTIU (2026-09-17, medido). A forma anterior era
  # `find "${REPO_ROOT}" -name "${g##*/}"`, e `${g##*/}` de `docs/evolution/research/**` é `**`:
  # um `-name '**'` casa QUALQUER arquivo do repo. Resultado: num destino sem `git init` toda regra
  # path-scoped passava trivialmente. Foi exatamente assim que um dogfood da porta declarou
  # "0 HARD" enquanto a porta real (repo git) reprovava — a guarda dava vereditos OPOSTOS nos dois
  # substratos, e o barato era o que eu media. Classe [[testar-no-caminho-errado-e-nao-testar]].
  # Agora o ramo não-git respeita o PREFIXO literal do glob, como o pathspec do git faz.
  local prefix root _hit
  # ⚠️ AS MESMAS DUAS DIVERGÊNCIAS DO RAMO GIT VALEM AQUI, e a bancada foi quem me mostrou: a
  #    sandbox de fixtures é montada com `tar` (sem `.git`), então é ESTE o ramo que a cobertura
  #    ponta-a-ponta exercita. Eu havia curado só o ramo git, e as três fixtures novas reprovaram —
  #    não por estarem erradas, mas por medirem o caminho que eu não tinha tocado. Classe
  #    [[testar-no-caminho-errado-e-nao-testar]], invertida: curei o caminho que eu media.
  #      · `*` NÃO cruza `/` no harness (medido por sonda): logo um sufixo com `*` procura em UM
  #        nível (`-maxdepth 1`), e só `**` é que desce a árvore;
  #      · braces EXPANDEM no harness: a expansão é de um nível, igual à do ramo git, e o casamento
  #        é por QUALQUER alternativa. Braces aninhadas ou com `/` dentro ficam de fora, de propósito.
  local _alts_ng _ang
  _alts_ng="$(_expand_braces "${g}")"
  while IFS= read -r _ang; do
    [ -n "${_ang}" ] || continue
    prefix="$(_glob_literal_prefix "${_ang}")"
    root="${REPO_ROOT}${prefix:+/${prefix}}"
    [ -e "${root}" ] || continue
    pat="${_ang##*/}"
    case "${_ang}" in
      *'**'*) _depth="" ;;                         # `**` desce a árvore
      *)      _depth="-maxdepth 1" ;;              # `*` sozinho fica NUM nível, como o harness
    esac
    case "${pat}" in
      ''|'*'|'**')                                 # sufixo puro-curinga: basta haver arquivo sob o prefixo
        _hit="$(find "${root}" ${_depth} -type f -not -path '*/.git/*' -print -quit 2>/dev/null)" ;;
      *)                                           # '**/*.kg.yaml' → '*.kg.yaml', procurado SOB o prefixo
        _hit="$(find "${root}" ${_depth} -name "${pat}" -not -path '*/.git/*' -print -quit 2>/dev/null)" ;;
    esac
    [ -n "${_hit}" ] && return 0                   # sem pipe: find seguido de grep -q é a corrida EPIPE de sempre
  done <<< "${_alts_ng}"
  return 1
}

check_rules_pathscoped() {
  local rules_dir="${CLAUDE_DIR}/rules"
  [ -d "${rules_dir}" ] || return 0          # sem rules/ → nada a checar (adotante)
  local rule globs g matched
  while IFS= read -r -d '' rule; do
    # ⚠️ O PREDICADO "A LENTE ESTÁ RASTREADA?" FOI TENTADO AQUI E RETIRADO, em 2026-09-29, e o
    #    porquê fica escrito para ninguém o reintroduzir no escuro. Ele era o 1o dos dois
    #    sobreviventes da regra duplicada fundida nesta; parecia barato e reprovou as CINCO fixtures
    #    desta própria regra. A causa: o harness de fixtures copia cada caso para
    #    `.claude/rules/selftest-fixture-probe.md`, que é UNTRACKED por construção — a guarda nova
    #    disparava primeiro e o predicado sob teste nunca rodava. E não há sinal que distinga a sonda
    #    do harness de uma lente que existe só na máquina do autor: as duas são `??` no git.
    #    Curar isso exigiria código de produção CIENTE DE TESTE (isentar um nome de arquivo do
    #    harness), o que é pior que o risco coberto — e o risco é pequeno, porque lente untracked
    #    não sobrevive ao `git add -A` que qualquer commit faz.
    #    GAP DECLARADO, com gatilho: se uma lente untracked de fato causar dano (adotante sem a
    #    doutrina, ou perda por `git clean`), o caminho é a guarda de RASTREAMENTO genérica do repo,
    #    não um predicado especial aqui.
    # (a0) A ÚNICA regra SEMPRE carregada (SAC-597, 2026-11-29): core-principles.md não tem `paths:` DE PROPÓSITO —
    #      o Claude Code carrega regra sem `paths:` no session_start (medido pelo hook instructions-loaded-log.sh).
    #      Ela é projeção do grafo e quem a julga é a REGRA 123 (Núcleo de princípios é projeção do grafo, teto 15);
    #      isentar pelo CAMINHO INTEIRO, e só este, impede que «sem paths:» vire porta para qualquer lente inchar o
    #      contexto (o harness carrega .claude/rules/ recursivo: um rules/x/core-principles.md não escapa).
    [ "${rule}" = "${rules_dir}/core-principles.md" ] && continue
    # (a1) CORPO não-vazio — o outro sobrevivente da REGRA 91 fundida: lente que só tem frontmatter
    #      é carregada pelo harness e não diz nada, que é gasto de contexto sem doutrina.
    if [ -z "$(awk 'NR>1 && /^---[[:space:]]*$/{f=1;next} f' "${rule}" | tr -d '[:space:]')" ]; then
      violation "HARD" "${rule}" "regra path-scoped com CORPO VAZIO — o harness a carregaria e ela não diria nada — escreva a doutrina abaixo do frontmatter, ou remova a regra"
      continue
    fi
    # (a) frontmatter com `paths:` — sem isso a regra nunca é elegível a carregar
    if ! grep -qE '^paths:' "${rule}"; then
      violation "HARD" "${rule}" "regra path-scoped sem 'paths:' no frontmatter — nunca carrega (regra que não chega ao modelo é indistinguível de regra ausente) — adicione 'paths:' com ao menos um glob no frontmatter da regra"
      continue
    fi
    # (b) ao menos um glob declarado
    # O `---` de fechamento do frontmatter TAMBÉM casa "^[[:space:]]*-", e sem o guard abaixo
    # ele entrava como o item de lista "--" — o ramo `paths:` VAZIO nunca disparava e caía no
    # ramo errado. Achado no dogfood da própria regra, 2026-08-03.
    # ⚠️ TRÊS FORMAS DE `paths:`, e o parser só lia UMA — medido contra o BINÁRIO em 2026-09-29, com
    #    lentes-sonda e o log `instructions-loaded.jsonl` (que registra `path_glob_match` com o arquivo
    #    que disparou). O harness ACEITA e CARREGA as três; este parser só via a lista em bloco, então
    #    acusava "paths: VAZIO" em lente VIVA:
    #      · bloco   `paths:\n  - "x/**"`      → já lido
    #      · escalar `paths: "x/**"`            → sonda CARREGOU; o parser devolvia vazio
    #      · flow    `paths: ["x/**", "y/**"]`  → sonda CARREGOU; o parser devolvia vazio
    #    Ler as três é ampliar o que a guarda ENXERGA, não afrouxar o que ela cobra: o predicado de
    #    casamento (linha abaixo) segue o mesmo, e as formas novas passam a ser julgadas por ele.
    globs="$(awk '
      /^---[[:space:]]*$/{f=0;next}
      /^paths:[[:space:]]*\[/ {                                    # flow-list numa linha
        line=$0; sub(/^paths:[[:space:]]*\[/,"",line); sub(/\].*$/,"",line)
        nglobs=split(line, parts, /[[:space:]]*,[[:space:]]*/)
        for (i=1;i<=nglobs;i++){ g=parts[i]
          gsub(/^[[:space:]]+|[[:space:]]+$/,"",g); gsub(/^["'"'"']|["'"'"']$/,"",g)
          if (g!="") print g }
        next }
      /^paths:[[:space:]]*[^[:space:]]/ {                           # escalar na mesma linha
        g=$0; sub(/^paths:[[:space:]]*/,"",g)
        gsub(/^[[:space:]]+|[[:space:]]+$/,"",g); gsub(/^["'"'"']|["'"'"']$/,"",g)
        if (g!="") print g
        next }
      /^paths:/{f=1;next}                                           # bloco: a lista vem abaixo
      /^[a-zA-Z_-]+:/{f=0}
      f&&/^[[:space:]]*-[[:space:]]+/{gsub(/^[[:space:]]*-[[:space:]]+/,""); gsub(/^["'"'"']|["'"'"']$/,""); print}
    ' "${rule}")"
    if [ -z "${globs}" ]; then
      violation "HARD" "${rule}" "'paths:' declarado mas VAZIO — nenhum glob, a regra nunca carrega — adicione ao menos um glob sob 'paths:' (ex.: '  - \"**/*.sh\"')"
      continue
    fi
    # (c) ao menos um glob casa arquivo RASTREADO — glob que não casa nada é regra morta
    matched=0
    while IFS= read -r g; do
      [ -n "${g}" ] || continue
      if _rule_glob_matches "${g}"; then matched=1; break; fi
    done <<< "${globs}"
    if [ "${matched}" -eq 0 ]; then
      # A allowlist do transporte separa a regra do objeto dela: `.claude/**` viaja inteiro, mas
      # `docs/evolution/` não (é infra LOCAL do alvo, por desenho do vendor-manifest). As duas
      # decisões estão certas isoladas; juntas produzem uma regra que SÓ PODE reprovar no alvo.
      # A guarda declara a isenção — nunca passa calada — e mantém a cobrança viva no `source`.
      if _rule_without_object_for_role "${globs}"; then
        violation "SOFT" "${rule}" "[papel/SEM-OBJETO] papel '$(_role)' não recebe o objeto desta regra: nenhum glob de 'paths:' ($(printf '%s' "${globs}" | tr '\n' ' ')) aponta para superfície que VIAJA (vendor-manifest.sh --emit-scrub-roots) — a regra chegou com o framework, o objeto dela é core-only; ela dorme aqui, e a cobrança segue HARD na fonte"
      else
        violation "HARD" "${rule}" "nenhum glob de 'paths:' casa arquivo rastreado ($(printf '%s' "${globs}" | tr '\n' ' ')) — a regra existe no disco e NUNCA carrega — corrija o glob para casar um arquivo real rastreado (git ls-files), ou remova a regra se obsoleta"
      fi
    fi
  done < <(_find "${rules_dir}" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 8 — Inventário canônico sincronizado com o filesystem [HARD]
# previne: inventário mentindo vs o filesystem real (contagem drifta)
#           docs/onion/inventory.md é gerado por inventory.sh (SSOT).
#           Regenera para um temp e compara: se divergir, alguém alterou
#           comandos/agentes/skills/KBs sem regenerar o inventário.
# ===========================================================================
check_inventory_sync() {
  local inv_script="${SCRIPT_DIR}/inventory.sh"
  local inv_file="${REPO_ROOT}/docs/onion/inventory.md"

  if [ ! -f "${inv_script}" ]; then
    violation "HARD" "${inv_script}" "inventory.sh ausente (SSOT do inventário não pode ser computada)"
    return
  fi
  if [ ! -f "${inv_file}" ]; then
    violation "HARD" "${inv_file}" "docs/onion/inventory.md ausente — rode 'bash .claude/validation/inventory.sh --markdown > docs/onion/inventory.md'"
    return
  fi

  local tmp
  tmp="$(mktemp)"
  if _gen_into "${tmp}" "${inv_file}" "${inv_file}" -- bash "${inv_script}" --markdown &&
     ! diff -q "${inv_file}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "${inv_file}" "$(_drift_tag)inventário desatualizado vs filesystem — regenere com '/meta:inventory' (bash .claude/validation/inventory.sh --markdown > docs/onion/inventory.md)"
  fi
  rm -f "${tmp}"
}

# ===========================================================================
# REGRA 62 — Projeção GERADA em sincronia com a fonte (docs/backlog.md) [HARD]
# previne: projeção gerada que envelhece calada — o item existe no grafo e some da superfície que as sessões leem
# aplica-se: source
#
# Gatilho medido (2026-08-28, PR #700/#701): escrevi uma migalha de diário e não rodei o
# `diary-index.sh`. A entrada existia no disco e NAO no index.md — o Tier-0 pointer que as
# sessões leem. O lint passou VERDE. Quem pegou foi o maestro perguntando, não mecanismo:
# a mesma assinatura de C_LACUNA_E_COBERTURA ("guarda que ninguém vê e guarda que ninguém
# roda falham igual"). O nó Q_INDICE_DO_DIARIO_SEM_CATRACA prescreveu a cura literal —
# "uma checagem determinística de projeção-vs-fonte no lint, irmã da que já existe para
# inventário" — e o resíduo do PR #703 classificou docs/backlog.md como irmão da lacuna.
#
# Por que aqui e não num cron: `/meta:backlog` não era chamado por NADA (nem hook, nem cron,
# nem lint) e auto-início é MOAT declarado (drive.md:22). Pendurar a detecção no lint dá o
# gatilho sem ferir a invariante: a máquina DETECTA, o humano ATUA.
#
# CORE-ONLY por desenho: um adotante não versiona docs/backlog.md nem o diário do core.
# "O CORE É O PIOR ORÁCULO DO QUE VIAJA" — 11 falsos-positivos no 1o adotante ensinaram.
# A PORTA standalone tem IS_DERIVED=0 e por isso a declaração `# aplica-se:` acima, medida em 2026-11-05: ela leva
# o house-codes.tsv e o gerador, não os grafos de onde os termos vêm. O gerador saía rc 1 por esquema sem termo, e o
# lint da porta reprovava uma projeção que ela não tem como regenerar. Ela recebe o arquivo pronto, do core.
# ===========================================================================
check_generated_projection_sync() {
  _na_for_role && return 0
  [ "${IS_DERIVED}" -eq 1 ] && return 0

  # {arquivo rastreado | gerador | comando de regeneração p/ a mensagem}
  #
  # SÓ o backlog, e a ausência do diário aqui é MEDIÇÃO, não esquecimento. Dois bloqueios
  # reais, achados ao tentar (2026-08-28):
  #   (1) `diary-index.sh` faz `REPO="${1:-...}"` — o 1o argumento é o CAMINHO DO REPO, não
  #       uma flag. Chamá-lo com `--markdown` criaria um diretório chamado `--markdown`.
  #       Ele não tem modo stdout, que é o que `_gen_into` exige.
  #   (2) o índice embute `Gerado em: <hoje>`. Comparação por bytes dispararia TODO DIA por
  #       mudança só de data — máquina de falso-positivo, a classe que esta regra existe
  #       para não ser.
  # Por isso Q_INDICE_DO_DIARIO_SEM_CATRACA segue ABERTO, com o gatilho refinado pelo que
  # se mediu, em vez de fechado por decreto. Ver o nó em guardas-revisao-2026-08.kg.yaml.
  # O glossário da glosa (2026-10-23): as linhas `term` do house-codes.tsv são projeção dos x_term dos grafos
  # (D_NOMES_NASCEM_CERTOS_NAS_TRES_CAMADAS_1023); o gerador regrava só o bloco entre os marcadores e mantém as
  # linhas à mão. O hook não pode chamar o vendor (carga de milissegundos), por isso a projeção é versionada.
  local -a projections=(
    "docs/backlog.md|${SCRIPT_DIR}/kg-backlog-project.sh|/meta:backlog"
    ".claude/validation/house-codes.tsv|${SCRIPT_DIR}/house-codes-gen.sh|bash .claude/validation/house-codes-gen.sh --write"
  )

  local row tracked gen fixcmd tmp
  for row in "${projections[@]}"; do
    tracked="${REPO_ROOT}/${row%%|*}"; row="${row#*|}"
    gen="${row%%|*}"; fixcmd="${row#*|}"

    # ausência do PAR (gerador ou projeção) = fora de escopo, não violação: é assim que
    # a R58 escapa de julgar repo que não tem o artefato. Silêncio aqui é correto.
    [ -f "${gen}" ] || continue
    [ -f "${tracked}" ] || continue
    # Honra --only (SAC-792): as projeções desta lista nascem dos grafos, então só o grafo, a projeção, o gerador ou um
    # dos motores (radar, este lint) a afetam. Sem isto, todo `--only` do selftest pagava ~42 s regenerando o
    # backlog dos grafos para julgar um README (medido em 2026-12-05). A passada cheia segue julgando sempre.
    if [ -n "${ONLY_PATH}" ]; then
      case "${ONLY_PATH}" in
        *.kg.yaml|*.kg.json|"${tracked}"|"${gen}"|*/kg-radar.sh|*/lint-artifacts.sh|*/kgssot-tools.sh|*/kg_vocab.py|*/status-factor.awk) : ;;
        *) continue ;;
      esac
    fi

    tmp="$(mktemp)"
    if _gen_into "${tmp}" "${tracked}" "${tracked}" -- bash "${gen}" --markdown &&
       ! diff -q "${tracked}" "${tmp}" >/dev/null 2>&1; then
      violation "$(_drift_sev)" "${tracked}" "$(_drift_tag)projeção desatualizada vs a fonte — regenere com '${fixcmd}'. Projeção que envelhece calada é pior que ausente: o item existe no disco e some da superfície que as sessões leem."
    fi
    rm -f "${tmp}"
  done
}

# ===========================================================================
# REGRA 80 — Números do harness saem de SSOT gerada, nunca de comentário [HARD]
# previne: contagem sobre o próprio harness escrita à mão, que envelhece calada e é citada como medição
#
# Gatilho MEDIDO (2026-09-08). Os números do harness viviam em COMENTÁRIO e divergiam entre
# si: `689 asserções` no `onion-selftest.yml` (duas vezes), `689` de novo no
# `onion-validate.yml`, `~850` numa análise — e a bancada daquele dia contou **1135**. Nenhum
# tinha gerador, nenhum tinha catraca, e — isto é o que importa — todos foram escritos por
# alguém que os mediu de verdade, na época. É a classe do painel inventado que esta onda
# apagou, um grau abaixo: não é ficção, é DEFASAGEM. As duas enganam igual, e a defasagem
# engana por mais tempo, porque um dia foi verdade e ninguém tem motivo para desconfiar.
#
# O QUE ELA NÃO FAZ, e a fronteira é o desenho todo: não julga se a bancada é BOA, nem quantas
# asserções PASSARAM. Ela garante que o que EXISTE está contado por máquina. O que RODOU é
# resultado de execução e vive na série histórica — o inventário imprime `⊘ NÃO MEDIDO` para
# isso em vez de um número, que é a terceira saída desta onda inteira.
#
# CUSTO: o gerador é estático de propósito (grep + git ls-files + dois helpers de ~0,2s).
# Contar famílias pelo `--list` custaria 2s a cada lint; conta-se pelo `^_family ` e a BANCADA
# prova que os dois números batem. Sem essa prova o barato poderia medir outra coisa que o
# caro — que é exatamente como um harness deixa de espelhar o runner.
# ===========================================================================
check_harness_inventory_drift() {
  # REGRA DE REPO, NÃO DE ARQUIVO — sai cedo sob `--only`, como `check_review_artifact` já fazia.
  # Sem isto, cada lint de arquivo ÚNICO regenerava a SSOT inteira (que chama rules-registry e
  # consumed-mode-check): a bancada invoca o lint centenas de vezes com `--only`, e a guarda
  # passava a custar segundos por caso sem julgar nada relacionado ao arquivo pedido.
  [ -n "${ONLY_PATH}" ] && return 0
  # CORE-ONLY, e não por timidez: `docs/onion/testing-inventory.md` é SSOT do harness DESTE
  # repo. O adotante recebe `.claude/validation/` vendorizado mas não tem (nem deve ter) o doc
  # do core — exigi-lo faria todo adotante NASCER VERMELHO num arquivo que não é dele. É a
  # mesma doutrina já escrita neste arquivo para as catracas de baseline.
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  local gen="${SCRIPT_DIR}/harness-inventory.sh"
  local tracked="${REPO_ROOT}/docs/onion/testing-inventory.md"
  [ -f "${gen}" ] || { violation "HARD" "${gen}" "harness-inventory.sh ausente — a SSOT dos números do harness não pode ser computada"; return; }
  if [ ! -f "${tracked}" ]; then
    violation "HARD" "${tracked}" "docs/onion/testing-inventory.md ausente — rode 'bash .claude/validation/harness-inventory.sh --markdown > docs/onion/testing-inventory.md'"
    return
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${tracked}" "docs/onion/testing-inventory.md" -- bash "${gen}" --markdown &&
     ! diff -q "${tracked}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "${tracked}" "$(_drift_tag)inventário do harness desatualizado vs o harness real — regenere com 'bash .claude/validation/harness-inventory.sh --markdown > docs/onion/testing-inventory.md'. Número do harness escrito à mão foi o que produziu '689 asserções' em três comentários de CI depois de deixar de ser verdade."
  fi
  rm -f "${tmp}"
}

# ===========================================================================
# REGRA 81 — Painel de estado é GERADO dos produtores, nunca redigido [HARD]
# previne: painel de testes com número sem produtor — metas redesenhadas como medição, que foi o defeito real deste repo
#
# Gatilho MEDIDO, e o cadáver estava no repo: até 2026-09-08 `testing-validation-system.md`
# publicava `Coverage: 85% · Unit Tests: 247 · Mutation: 74% · Bugs Found: 12`. NENHUM tinha
# produtor — eram as metas da seção anterior redesenhadas como medição, num documento sobre
# TESTES. Sobreviveu meses porque ninguém desconfia de uma tabela.
#
# O QUE ESTA REGRA GARANTE, e é só isto: que o painel publicado é BYTE-A-BYTE o que o gerador
# produz. Ela NÃO julga se os produtores medem bem — isso é das guardas de cada um. Mas fecha o
# caminho pelo qual o painel inventado nasceu: alguém DIGITAR um número ali.
#
# As outras quatro defesas vivem no gerador, não aqui, porque são propriedades da GERAÇÃO:
# célula sem comando não é impressa · métrica sem produtor imprime ⊘ NÃO MEDIDO · zero produtor
# vivo derruba o gerador · o painel não imprime "hoje" (artefato catracado com data de hoje
# produz uma HARD por dia, e guarda que grita sem motivo ensina a ser ignorada).
#
# DESDE 2026-10-13 (passo A de D_MERGE_PROCESS_ONION_2026_10): o versionado é a saída de `--markdown`,
# em que os contadores que todo PR muda (resíduos da REGRA 56, asserções, famílias, regras) saem como
# `↻ ao vivo` — o número é calculado na hora por `testing-state.sh --live`, nunca commitado NESTE arquivo. A garantia
# desta regra NÃO afrouxa: o byte-a-byte segue contra `--markdown`, então gravar a saída de `--live` no
# arquivo, ou digitar um número numa célula `↻`, reprova igual. O que mudou é que o painel deixou de ser
# alterado por PR (medido: entrava em 59 de 60 PRs) e dois PRs paralelos não colidem mais nele.
# ===========================================================================
check_testing_state_drift() {
  # REGRA DE REPO, NÃO DE ARQUIVO (mesma razão da REGRA 80) — e aqui pesa mais: o painel chama
  # TRÊS produtores, então um `--only` de uma linha disparava a geração do painel inteiro.
  [ -n "${ONLY_PATH}" ] && return 0
  # CORE-ONLY pela mesma razão da REGRA 80: o painel é deste repo; exigi-lo do adotante o faria
  # nascer vermelho num arquivo que não é dele.
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  local gen="${SCRIPT_DIR}/testing-state.sh"
  local tracked="${REPO_ROOT}/docs/onion/testing-state.md"
  [ -f "${gen}" ] || { violation "HARD" "${gen}" "testing-state.sh ausente — o painel não pode ser computado"; return; }
  if [ ! -f "${tracked}" ]; then
    violation "HARD" "${tracked}" "docs/onion/testing-state.md ausente — rode 'bash .claude/validation/testing-state.sh --markdown > docs/onion/testing-state.md'"
    return
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${tracked}" "docs/onion/testing-state.md" -- bash "${gen}" --markdown &&
     ! diff -q "${tracked}" "${tmp}" >/dev/null 2>&1; then
    local _why="painel de estado desatualizado vs os produtores"
    # diagnóstico nomeado do erro provável desde o modo --live: o número vivo foi versionado
    grep -q 'SAÍDA AO VIVO' "${tracked}" 2>/dev/null && _why="o painel versionado é a saída de --live (números vivos não moram no git)"
    violation "$(_drift_sev)" "${tracked}" "$(_drift_tag)${_why} — regenere com 'bash .claude/validation/testing-state.sh --markdown > docs/onion/testing-state.md'. O painel anterior deste repo publicava 'Coverage: 85%' sem produtor nenhum; a catraca existe para que um número digitado à mão não sobreviva a um lint."
  fi
  rm -f "${tmp}"
}

# ===========================================================================
# REGRA 63 — Colheita de grafo emite os ids colhidos no resíduo de revisão [HARD]
# previne: nó removido de um .kg.yaml sem registro consultável de que existiu — a promessa "a história fica no artefato de revisão" cumprida só na letra
#
# Gatilho MEDIDO (Elenxo de 2026-08-29, PR #710). O `meta:` do fios-abertos promete que,
# ao colher, "a história fica no git E no artefato de revisão". Medição: o git cumpre; o
# RESÍDUO não cumpre nada. O da colheita de 2026-08-28 (chore-harvest-fios-abertos-onda1)
# nomeia 2 ids — os PRESERVADOS — e ZERO dos 18 apagados. Consequência medida: 14 dos 18
# conceitos não existem hoje em nenhum artefato consultável do repo.
#
# Esta regra NÃO proíbe colher e NÃO obriga a arquivar — o Elenxo derrubou "mover" como
# cura (não preserva envelhecimento; `archive: on` já produziu 319 abertos fora da fila).
# Ela mecaniza a promessa que JÁ ESTÁ ESCRITA: quem apaga um nó, NOMEIA o que apagou, no
# artefato que a REGRA 56 já obriga a existir. Custo zero de estrutura nova.
#
# Só morde quando há remoção de nó: PR que não colhe não é julgado.
# ===========================================================================
check_harvest_names_removed_nodes() {
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  command -v git >/dev/null 2>&1 || return 0

  local default_branch base branch slug art
  # `|| true` OBRIGATORIO: sob `set -euo pipefail` (linha 74), um pipeline cujo PRIMEIRO
  # elemento falha devolve erro mesmo com o `sed` sucedendo — e a atribuicao morta MATA O
  # LINT INTEIRO, deixando toda guarda posterior sem rodar. Medido: em sandbox sem git, 11
  # fixtures falharam com "esperava violacao, nenhuma apareceu" — o lint abortava aqui e as
  # guardas seguintes nunca eram alcancadas. `2>/dev/null` esconde o stderr, NAO o exit code.
  default_branch="$(git -C "${REPO_ROOT}" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##' || true)"
  [ -n "${default_branch}" ] || default_branch="main"
  # Resolucao de base em CASCATA, e o silencio final e DECLARADO. No CI o checkout costuma nao
  # ter `main` local nem `origin/HEAD` setado: a versao anterior devolvia base vazia e retornava
  # 0 CALADA — a guarda ficava MORTA no unico ambiente que a executa em todo PR. Fail-open com
  # cara de aprovacao, a mesma classe que este PR corrige noutros dois pontos.
  local ref
  for ref in "origin/${default_branch}" "${default_branch}" "origin/main" "main" "origin/master"; do
    base="$(git -C "${REPO_ROOT}" merge-base "${ref}" HEAD 2>/dev/null || true)"
    [ -n "${base}" ] && break
  done
  if [ -z "${base}" ]; then
    violation "SOFT" "docs/onion/graph" "REGRA 63 nao pode julgar: nenhuma base de comparacao resolvivel (tentadas origin/${default_branch}, ${default_branch}, origin/main, main, origin/master). A guarda declara que NAO SABE em vez de passar em silencio"
    return 0
  fi

  branch="$(git -C "${REPO_ROOT}" branch --show-current 2>/dev/null || true)"
  [ -n "${branch}" ] || return 0
  [ "${branch}" = "${default_branch}" ] && return 0   # em main não há PR a julgar

  # ids REMOVIDOS de qualquer .kg.yaml neste ramo. `-  - id:` é a assinatura da colheita.
  local removed
  # O diff de linhas não sabe o que é MOVER: um nó que só mudou de lugar aparece como `-  - id:` e
  # `+  - id:` no mesmo diff. Sem descontar os readicionados, a guarda acusava colheita de nó que
  # continua no grafo (falso positivo medido em 2026-10-07, ao colher uma fila e inserir nós antes
  # das arestas: o último nó "saiu" e "voltou" no diff, e o HARD pedia para nomear um id vivo).
  local _kgdiff added
  # GRAFO RETIRADO DA ÁRVORE (2026-10-13): o grafo INTEIRO apagado, declarado por linha de CAMINHO (sem
  # `::`) no ledger `docs/evolution/kg-retired-from-tree.tsv`, não é colheita a nomear — nomear os ids no
  # resíduo republicaria, num repo PÚBLICO, o que a retirada tirou (o caso que a pagou: grafos de dados
  # pessoais, ids incluídos). Mesmo espírito do `x_renamed_from` abaixo: isenta por DECLARAÇÃO no dado,
  # nunca por omissão. Duas travas: o arquivo tem de estar AUSENTE da árvore (grafo vivo segue cobrado) e
  # a isenção é DECLARADA em SOFT no ramo que apaga (nunca silêncio).
  local _ret_ledger="${REPO_ROOT}/docs/evolution/kg-retired-from-tree.tsv" _ret_excl=() _rp _nret=0
  if [ -f "${_ret_ledger}" ]; then
    while IFS= read -r _rp; do
      [ -n "${_rp}" ] || continue
      case "${_rp}" in *::*) continue ;; esac
      [ -e "${REPO_ROOT}/${_rp}" ] && continue
      _ret_excl+=(":(exclude)${_rp}")
      if [ -n "$(git -C "${REPO_ROOT}" diff --name-only --diff-filter=D "${base}" HEAD -- "${_rp}" 2>/dev/null || true)" ]; then
        _nret=$((_nret + 1))
      fi
    done < <(grep -vE '^[[:space:]]*(#|$)' "${_ret_ledger}" 2>/dev/null | cut -f1 | sort -u || true)
  fi
  if [ "${_nret}" -gt 0 ]; then
    violation "SOFT" "docs/evolution/kg-retired-from-tree.tsv" "REGRA 63: ${_nret} grafo(s) INTEIRO(s) retirado(s) da árvore neste ramo por decisão registrada no ledger — os ids deles NÃO são cobrados no resíduo (nomeá-los republicaria o que saiu). Declarado, não verificado: confira o ledger no diff"
  fi
  _kgdiff="$(git -C "${REPO_ROOT}" diff --no-ext-diff --no-color "${base}" HEAD -- '*.kg.yaml' ${_ret_excl[@]+"${_ret_excl[@]}"} 2>/dev/null || true)"
  removed="$(grep -E '^-[[:space:]]*-[[:space:]]*id:' <<< "${_kgdiff}" \
             | sed -E 's/^-[[:space:]]*-[[:space:]]*id:[[:space:]]*//; s/[[:space:]]*$//' | sort -u || true)"
  added="$(grep -E '^[+][[:space:]]*-[[:space:]]*id:' <<< "${_kgdiff}" \
             | sed -E 's/^[+][[:space:]]*-[[:space:]]*id:[[:space:]]*//; s/[[:space:]]*$//' | sort -u || true)"
  [ -n "${added}" ] && removed="$(comm -23 <(printf '%s\n' "${removed}") <(printf '%s\n' "${added}") | sed '/^$/d')"
  # RENOME não é colheita (SAC-99, 2026-10-11): o nó renomeado declara `x_renamed_from: "<sha256[:12] do id
  # antigo>"`, e o id antigo cujo hash aparece numa linha ADICIONADA do diff sai da cobrança. Por HASH e não
  # pelo id: o renome do SAC-99 existiu para TIRAR um nome privado do id, e cobrar o id antigo verbatim no
  # resíduo obrigaria a gravar o nome de novo (o refutador mediu: 4 vezes). Nada se perde — o nó segue no grafo.
  local _ren _rid _h _keep=""
  _ren="$(grep -E '^[+][[:space:]]+x_renamed_from:' <<< "${_kgdiff}" \
          | sed -E 's/^[+][[:space:]]+x_renamed_from:[[:space:]]*//; s/["'"'"'[:space:]]//g' || true)"
  if [ -n "${_ren}" ] && [ -n "${removed}" ]; then
    while IFS= read -r _rid; do
      [ -n "${_rid}" ] || continue
      _h="$(printf '%s' "${_rid}" | sha256sum 2>/dev/null)"; _h="${_h:0:12}"
      grep -qxF -- "${_h}" <<< "${_ren}" || _keep="${_keep}${_rid}
"
    done <<< "${removed}"
    removed="$(sed '/^$/d' <<< "${_keep}")"
  fi
  [ -n "${removed}" ] || return 0   # não houve colheita → nada a julgar

  slug="$(printf '%s' "${branch}" | tr '/' '-')"
  art="${REPO_ROOT}/docs/evolution/review/${slug}.md"
  if [ ! -f "${art}" ]; then
    violation "HARD" "docs/evolution/review/${slug}.md" "este ramo REMOVE nó(s) de .kg.yaml e não há resíduo de revisão — a colheita tem de NOMEAR o que apagou (a REGRA 56 já exige o artefato; esta exige o conteúdo)"
    return
  fi

  local id missing=0 missing_ids=""
  while IFS= read -r id; do
    [ -n "${id}" ] || continue
    grep -qF "${id}" "${art}" || { missing=$((missing + 1)); missing_ids="${missing_ids} ${id}"; }
  done <<< "${removed}"

  if [ "${missing}" -gt 0 ]; then
    violation "HARD" "docs/evolution/review/${slug}.md" "colheita sem registro: ${missing} id(s) removido(s) de .kg.yaml NÃO aparecem no resíduo —${missing_ids}. O que se apaga sem nomear deixa de existir para quem vier depois: 14 de 18 conceitos da colheita de 2026-08-28 não existem hoje em nenhum artefato consultável"
  fi
}

# ===========================================================================
# REGRA 20 — Capability Contract: tier de conformance cumprido [HARD]
# previne: componente reivindica um tier de conformance que não cumpre
#           Cada verticals/<name>.manifest.sh declara CONFORMANCE (bronze|silver|
#           gold) + PROVIDES/REQUIRES/LOADS. Valida o tier reivindicado:
#             bronze = provides + description + version presentes
#             silver = bronze + cada REQUIRES (type:value) resolve no filesystem
#             gold   = silver + LOADS presente
#           Reivindicar acima do cumprido = HARD (auto-descrição honesta).
# ===========================================================================
check_capability_conformance() {
  local vdir="${SCRIPT_DIR}/../utils/marketplace/verticals"
  [ -d "${vdir}" ] || return 0
  # ⚠️ NUNCA blanket-skip aqui: o selftest r20 exercita ESTA guarda via --only (fixture
  # bad-overclaim injetada como manifesto) — um `[ -n ONLY_PATH ] && return 0` a cegaria e o r20
  # falharia em silêncio. Provado por sabotagem no Elenxo 2026-08-13.
  # O filtro compara por INODE (-ef), não por string, e isso mata DUAS classes de uma vez
  # (2º Elenxo): (a) string-compare exigia normalizar o vdir (que carrega `validation/../utils/`
  # literal) E o ONLY_PATH — e a normalização só cobre o ramo relativo; um --only absoluto com
  # `/./` ou `//` desligava a REGRA 20 INTEIRA em silêncio; (b) o `cd` da normalização, sob
  # `set -euo pipefail`, matava o lint sem sumário se o dir sumisse/perdesse permissão — a classe
  # morte-silenciosa que este arquivo já documenta 4 vezes. `-ef` resolve as duas sem cd.
  local manifest report name claimed bronze silver gold unresolved met
  for manifest in "${vdir}"/*.manifest.sh; do
    [ -f "${manifest}" ] || continue
    if [ -n "${ONLY_PATH}" ] && ! [ "${manifest}" -ef "${ONLY_PATH}" ]; then continue; fi
    # Subshell: source o manifesto e computa os tiers cumpridos + requires não-resolvidos.
    report="$(
      REPO_ROOT="${REPO_ROOT}"
      . "${manifest}" >/dev/null 2>&1
      claimed="${CONFORMANCE:-bronze}"
      b=1; { [ "${#PROVIDES[@]}" -gt 0 ] && [ -n "${PLUGIN_DESC:-}" ] && [ -n "${PLUGIN_VERSION:-}" ]; } || b=0
      un=""
      for r in "${REQUIRES[@]:-}"; do
        [ -n "${r}" ] || continue
        ty="${r%%:*}"; va="${r#*:}"; ok=0
        case "${ty}" in
          agent)      grep -q . <<< "$(find "${REPO_ROOT}/.claude/agents" -name "${va}.md" 2>/dev/null)" && ok=1 ;;
          command)    grep -q . <<< "$(find "${REPO_ROOT}/.claude/commands" -name "${va}.md" 2>/dev/null)" && ok=1 ;;
          skill)      [ -d "${REPO_ROOT}/.claude/skills/${va}" ] && ok=1 ;;
          validation) [ -f "${REPO_ROOT}/.claude/validation/${va}" ] && ok=1 ;;
          util)       [ -d "${REPO_ROOT}/.claude/utils/${va}" ] && ok=1 ;;
          template)   [ -f "${REPO_ROOT}/.claude/commands/common/templates/${va}" ] && ok=1 ;;
          env)        grep -q "^${va}=" "${REPO_ROOT}/.env.example" 2>/dev/null && ok=1 ;;
          kb)         [ -e "${REPO_ROOT}/docs/knowledge-base/${va}" ] && ok=1 ;;
          *)          ok=0 ;;
        esac
        [ "${ok}" = 1 ] || un="${un} ${r}"
      done
      s=1; { [ "${b}" = 1 ] && [ -z "${un}" ]; } || s=0
      g=1; { [ "${s}" = 1 ] && [ "${#LOADS[@]}" -gt 0 ]; } || g=0
      printf 'NAME=%s\nCLAIMED=%s\nB=%s\nS=%s\nG=%s\nUN=%s\n' "${PLUGIN_NAME:-?}" "${claimed}" "${b}" "${s}" "${g}" "${un# }"
    )"
    name="$(printf '%s' "${report}" | sed -n 's/^NAME=//p')"
    claimed="$(printf '%s' "${report}" | sed -n 's/^CLAIMED=//p')"
    bronze="$(printf '%s' "${report}" | sed -n 's/^B=//p')"
    silver="$(printf '%s' "${report}" | sed -n 's/^S=//p')"
    gold="$(printf '%s' "${report}" | sed -n 's/^G=//p')"
    unresolved="$(printf '%s' "${report}" | sed -n 's/^UN=//p')"
    # met = maior tier cumprido
    met="none"; [ "${bronze}" = 1 ] && met="bronze"; [ "${silver}" = 1 ] && met="silver"; [ "${gold}" = 1 ] && met="gold"
    # rank p/ comparar
    rank() { case "$1" in bronze) echo 1;; silver) echo 2;; gold) echo 3;; *) echo 0;; esac; }
    if [ "$(rank "${claimed}")" -gt "$(rank "${met}")" ]; then
      local why=""; [ -n "${unresolved}" ] && why=" (requires não-resolvidos:${unresolved})"
      violation "HARD" "verticals/${name}.manifest.sh" "capability: reivindica '${claimed}' mas só cumpre '${met}'${why} — ajuste CONFORMANCE ou as deps/loads"
    fi
  done
}

# ===========================================================================
# REGRA 37 — Mapa role→bundle (roles.yaml) consistente com os verticais [HARD]
# previne: mapa role->bundle (roles.yaml) driftando dos verticais
#           Todo vertical nomeado em roles.yaml (base/optional de qualquer papel)
#           deve ter manifesto em verticals/ E estar registrado no marketplace.json.
#           Impede roles.yaml apontar p/ vertical inexistente. Pula gracioso sem python3/yaml.
# ===========================================================================
check_role_bundle_sync() {
  # GATE sob --only (Elenxo 2026-08-13, KG: docs/onion/graph/elenxo-mecanismos-lint-2026-08-13.kg.yaml):
  # guarda de estado GLOBAL que rodava inteira em toda invocação --only custava segundos para validar 1
  # arquivo alheio. O gate decide pela ÁREA da guarda — e a área tem de incluir TODA fonte que ela lê,
  # não só o prefixo óbvio (a 1ª versão do gate da antiga REGRA 19 (Plugins de vertical sincronizados com as fontes) casava só o prefixo e ficou cega a
  # drift de fonte via --only: 2 HARD engolidas, provado pelo 2º Elenxo). Este é o racional que as
  # outras guardas citam ("ver o racional em check_role_bundle_sync"); morava na check_plugins_sync,
  # que saiu com a REGRA 19 (Plugins de vertical sincronizados com as fontes) na F4 das portas (2026-10-10). Inclui commands/meta/:
  # a REGRA valida work_tool -> comando EXISTENTE, então rename/delete de um comando meta tem de
  # disparar (2º Elenxo provou a cegueira com mv co-deliver.md: o PRE acusava, o gate estreito não).
  if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in */utils/marketplace/*|*/.claude-plugin/*|*/commands/meta/*) : ;; *) return 0 ;; esac; fi
  local roles="${SCRIPT_DIR}/../utils/marketplace/roles.yaml"
  local vdir="${SCRIPT_DIR}/../utils/marketplace/verticals"
  local mkt="${REPO_ROOT}/.claude-plugin/marketplace.json"
  # consumidor não carrega marketplace.json — guarda por PAPEL, não só por ferramenta (sinal de campo 2026-07-10: 12 HARD falsos bloqueavam todo commit do adotante)
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  _publishes_marketplace || return 0     # porta que não publica o catálogo — F2 das portas
  [ -f "${roles}" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  python3 -c "import yaml" >/dev/null 2>&1 || return 0
  local refs v
  refs="$(python3 - "${roles}" <<'PY'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1])) or {}
s = set()
for role, spec in (d.get("roles") or {}).items():
    for key in ("base", "optional"):
        for x in ((spec or {}).get(key) or []):
            s.add(x)
print("\n".join(sorted(s)))
PY
)"
  for v in ${refs}; do
    [ -n "${v}" ] || continue
    [ -f "${vdir}/${v}.manifest.sh" ] || violation "HARD" "utils/marketplace/roles.yaml" "papel referencia vertical '${v}' sem manifesto em verticals/${v}.manifest.sh — crie com /meta:create-vertical ${v} --plugin (materializa manifesto + marketplace.json)"
    grep -q "\"${v}\"" "${mkt}" 2>/dev/null || violation "HARD" "utils/marketplace/roles.yaml" "vertical '${v}' referenciado em roles.yaml não registrado no marketplace.json — registre '${v}' em .claude-plugin/marketplace.json (mesmo padrão dos demais verticais)"
  done

  # --- WORK_TOOLS (eixo cross-cutting, 2026-07-19) — drift-guard próprio ---
  #   (1) todo `work_tools:` de papel referencia um set válido (ou none/tbd);
  #   (2) todo tool nomeado em work_tool_sets resolve a um comando real .claude/commands/meta/<tool>.md;
  #   (3) o conjunto `full` está coberto pelo manifesto onion — o núcleo absorveu onion-work-tools em 2026-09-04 (roles.yaml <-> manifesto).
  #   (4) PARTIÇÃO (2026-10-10, F2 das portas): todo comando de commands/meta/ (menos o README) mora em
  #       EXATAMENTE um conjunto. Os conjuntos são à mão (meta_factory, federation, adoption...) e o corte
  #       por papel os CONSOME; sem esta cobrança, comando novo não classificado viajaria ou sumiria por
  #       default, e em silêncio — a lição "lista escrita à mão envelhece pelo que se acrescenta depois".
  #   (5) a ALLOWLIST de papel (o mini) nomeia caminhos que existem: allowlist com caminho morto encolhe a
  #       porta sem ninguém notar (o vendor-manifest só AVISA, porque a decisão é de quem escreveu a lista).
  local wt_out kind a b
  wt_out="$(python3 - "${roles}" "${REPO_ROOT}" "$(_role)" <<'PY'
import sys, yaml, os
d = yaml.safe_load(open(sys.argv[1])) or {}
root, me = sys.argv[2], sys.argv[3]
sets = d.get("work_tool_sets") or {}
# O comando de um conjunto só é COBRADO no repo cujo papel o recebe (2026-10-10, passada adversarial da
# F2): o roles.yaml viaja inteiro, e um standalone que publica o próprio catálogo levava 12 HARD por
# "adopt/co-*/federation-* sem comando" — exatamente o que a matriz tira dele. Papel desconhecido ou
# source: cobra tudo, como antes.
mine = None
spec_me = (d.get("roles") or {}).get(me)
if me != "source" and spec_me is not None:
    wt_me = spec_me.get("work_tools")
    mine = set()
    for n in (wt_me if isinstance(wt_me, list) else [wt_me]):
        mine |= set(sets.get(n) or [])
valid = set(sets.keys()) | {"none", "tbd"}
for role, spec in (d.get("roles") or {}).items():
    wt = (spec or {}).get("work_tools")
    for w in (wt if isinstance(wt, list) else [wt]):
        if w is not None and w not in valid:
            print("BADSET\t%s\t%s" % (role, w))
    al = (spec or {}).get("allowlist") or {}
    for key in ("commands", "agents", "skills", "support"):
        for x in (al.get(key) or []):
            if not os.path.exists(os.path.join(root, ".claude", x)):
                print("ALLOWDEAD\t%s\t%s" % (role, x))
    # OVERLAYS (F5 das portas): a fonte de cada um tem de existir — mas só onde portas se materializam
    # (o motor está aqui). O roles.yaml viaja; as fontes, em ops/, não, e cobrá-las numa porta seria
    # cobrar o que a matriz não lhe dá.
    if os.path.isfile(os.path.join(root, "ops", "materialize-door.sh")):
        for dst, src in sorted((al.get("overlays") or {}).items()):
            if not os.path.isfile(os.path.join(root, str(src))):
                print("OVERDEAD\t%s\t%s" % (role, src))
owner = {}
for name, lst in sets.items():
    for t in (lst or []):
        if mine is None or t in mine:
            print("TOOL\t%s\t" % t)
        owner.setdefault(t, []).append(name)
for t, names in sorted(owner.items()):
    if len(names) > 1:
        print("DUPSET\t%s\t%s" % (t, ",".join(names)))
# adoption_keeps (2026-10-11, papel de ADOÇÃO ≠ papel de PORTA): o que o adotado mantém e a porta do mesmo
# papel não leva. Nome fora da partição seria capacidade prometida que o corte não sabe entregar.
for role, spec in (d.get("roles") or {}).items():
    for t in ((spec or {}).get("adoption_keeps") or []):
        # e nunca um comando de ADOÇÃO: o companheiro dele (utils/adopt/) segue cortado do standalone, e o
        # comando nasceria morto no adotado (passada adversarial de 2026-10-11)
        if t not in owner or "adoption" in owner.get(t, []):
            print("KEEPBAD\t%s\t%s" % (role, t))
mdir = os.path.join(root, ".claude", "commands", "meta")
# A partição julga o que é RASTREADO (o que o transporte pode levar): a bancada planta sondas não
# rastreadas em commands/meta/ para testar OUTRAS regras, e contá-las reprovava 3 casos alheios (medido
# no gate). Fora de um repo git não há "rastreado" a julgar, e a partição NÃO roda: o sandbox da
# bancada de fixtures é cópia sem git, e contar o diretório ali reprovava sondas de outras regras.
import subprocess
names = None
try:
    out = subprocess.run(["git", "-C", root, "rev-parse", "--show-toplevel"], capture_output=True, check=True).stdout.decode().strip()
    if os.path.realpath(out) == os.path.realpath(root):
        out = subprocess.run(["git", "-C", root, "ls-files", "-z", "--", ".claude/commands/meta"],
                             capture_output=True, check=True).stdout.decode("utf-8", "replace")
        names = sorted(os.path.basename(p) for p in out.split("\0") if p)
except Exception:
    names = None
if sets and names:
    for f in names:
        if f.endswith(".md") and f != "README.md" and f[:-3] not in owner:
            print("UNSET\t%s\t" % f[:-3])
PY
)"
  while IFS=$'\t' read -r kind a b; do
    case "${kind}" in
      BADSET) violation "HARD" "utils/marketplace/roles.yaml" "papel '${a}' referencia work_tools set '${b}' inexistente em work_tool_sets" ;;
      TOOL) [ -f "${REPO_ROOT}/.claude/commands/meta/${a}.md" ] || violation "HARD" "utils/marketplace/roles.yaml" "work_tool '${a}' sem comando em .claude/commands/meta/${a}.md — crie com /meta:create-command ${a} (ou corrija o nome em work_tool_sets se foi digitado errado)" ;;
      DUPSET) violation "HARD" "utils/marketplace/roles.yaml" "work_tool '${a}' está em MAIS DE UM conjunto (${b}) — os conjuntos particionam commands/meta/: deixe o comando em um só" ;;
      KEEPBAD) violation "HARD" "utils/marketplace/roles.yaml" "o papel '${a}' declara adoption_keeps '${b}', que não está em NENHUM work_tool_set ou é do conjunto adoption — o adotado receberia um nome que o corte não sabe entregar (ou um comando sem o motor dele); corrija o nome ou classifique o comando" ;;
      UNSET) violation "HARD" "utils/marketplace/roles.yaml" "comando /meta:${a} não está em NENHUM work_tool_set — classifique-o (full, meta_factory, federation, adoption ou pending) em roles.yaml; sem classificação o corte por papel decide por default, em silêncio" ;;
      ALLOWDEAD) violation "HARD" "utils/marketplace/roles.yaml" "a allowlist do papel '${a}' nomeia '.claude/${b}', que não existe — corrija o caminho ou tire-o da lista" ;;
      OVERDEAD) violation "HARD" "utils/marketplace/roles.yaml" "o overlay do papel '${a}' aponta a fonte '${b}', que não existe — a porta sairia sem o arquivo próprio dela (o materializador recusa); crie a fonte ou corrija o caminho" ;;
    esac
  done <<< "${wt_out}"
  local wtman="${vdir}/onion.manifest.sh" ft   # 2026-09-04: onion absorveu onion-work-tools (F2)
  if [ -f "${wtman}" ]; then
    for ft in $(python3 -c "import yaml; d=yaml.safe_load(open('${roles}')) or {}; print(' '.join((d.get('work_tool_sets') or {}).get('full') or []))" 2>/dev/null); do
      grep -q "commands/meta/${ft}.md" "${wtman}" || violation "HARD" "utils/marketplace/verticals/onion.manifest.sh" "work_tool 'full:${ft}' (roles.yaml) ausente do manifesto onion (núcleo) — adicione 'commands/meta/${ft}.md' ao manifesto onion.manifest.sh"
    done
  fi
}

# ===========================================================================
# REGRA 61 — Fronteira de MOAT: manifesto de plugin publicável não vaza adoção, federação nem grafo privado [HARD]
# previne: publicar a ADOÇÃO e a FEDERAÇÃO (adopt/federation-*/co-*/marketplace/decouple) ou o SSOT PRIVADO
#           do core (docs/onion/graph/*) num plugin distribuível. Até 2026-10-10 a regra também barrava a
#           meta-fábrica (create-*/evolve/absorb-skill); a matriz das portas (D_MATRIZ_DE_PORTAS_2026_10,
#           decisão do maestro de 2026-10-09) a libera para standalone e plugins. A doutrina L1-distribui/L2-L3-moat vira
#           MECANISMO: vazar o moat é erro de lint, não questão de lembrar. Checa as FONTES DECLARADAS
#           (arrays do manifesto), não a prosa — sourcia o manifesto (como o assemble-plugin.sh faz),
#           então comentário/descrição que MENCIONE a meta-fábrica não dispara; só a lista real de fontes.
#           F4 DAS PORTAS (2026-10-10): esta é a metade da DECLARAÇÃO. A metade do RESULTADO (nenhum arquivo
#           de moat dentro do plugin MONTADO) roda na publicação, no plugin-bundle-check.sh, sobre o bundle.
# ===========================================================================
check_moat_boundary() {
  if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in */utils/marketplace/*) : ;; *) return 0 ;; esac; fi
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  local vdir="${SCRIPT_DIR}/../utils/marketplace/verticals" root="${REPO_ROOT}" m src entry files ef bn bad abs
  [ -d "${vdir}" ] || return 0
  # DENYLIST por BASENAME de ADOÇÃO e FEDERAÇÃO (comandos achatam no plugin → basename é o que resta) +
  # por PATH (utils/adopt|marketplace|federation|federation-transport|co-evolution, a skill onion-publish
  # e QUALQUER *.kg.yaml — o SSOT é do adotante).
  # ⚠️ A FRONTEIRA MUDOU EM 2026-10-10 (F2 das portas, SAC-91), por decisão do maestro registrada em
  # D_MATRIZ_DE_PORTAS_2026_10: "plugins = a mesma superfície do standalone", e o standalone LEVA a
  # meta-fábrica. Até a F2 esta regra barrava create-*, absorb-skill e evolve como moat; agora eles
  # PODEM entrar num manifesto publicável (o empacotamento é da F4, SAC-93), e o que a regra protege é
  # o que a matriz tira do standalone: adoção (adopt, federation-*, onion-publish, decouple, o motor do
  # marketplace) e federação. Por isso co-evolve e co-relay, que eram "upstream permitido por desenho",
  # passaram a ser barrados: a matriz os nomeia entre o que sai. personality-sync também: desde 2026-10-11
  # ele mora no conjunto `federation` do roles.yaml (decisão do maestro), e federação não se publica.
  # O grafo (*.kg.yaml) segue moat em todo papel: é o SSOT privado, não fábrica.
  local moat_base='^(adopt|federation-.*|co-(announce|deliver|evolve|relay)|co-evolution-inbox-check|personality-sync|decouple-source|assemble-plugin|generate-marketplace|materialize-marketplace-repo)\.(md|sh)$'
  local moat_path='(/utils/adopt/|/utils/marketplace/|/utils/federation/|/utils/federation-transport/|/utils/co-evolution/|/skills/onion-publish/|\.kg\.yaml$)'
  for m in "${vdir}"/*.manifest.sh; do
    [ -f "${m}" ] || continue
    src="$( set +u; . "${m}" >/dev/null 2>&1; printf '%s\n' \
      "${COMMANDS[@]-}" "${AGENTS[@]-}" "${UTILS[@]-}" "${VALIDATION[@]-}" \
      "${SKILLS[@]-}" "${HOOKS[@]-}" "${DOCS[@]-}" "${TEMPLATES[@]-}" 2>/dev/null | grep -v '^[[:space:]]*$' )"
    bad=""
    while IFS= read -r entry; do
      [ -n "${entry}" ] || continue
      # EXPANDE como o assembler (dir → cp -R arrasta tudo; arquivo/inexistente → ele mesmo). Fecha o
      # bypass por diretório-pai (declarar commands/meta arrastaria a fábrica sem casar a string).
      abs="${root}/${entry}"
      if [ -d "${abs}" ]; then
        files="$(cd "${root}" && find "${entry}" -type f 2>/dev/null)"
      else
        files="${entry}"
      fi
      while IFS= read -r ef; do
        [ -n "${ef}" ] || continue
        bn="$(basename "${ef}")"
        if grep -qE "${moat_base}" <<< "${bn}" || grep -qE "${moat_path}" <<< "/${ef}"; then
          bad="${bad}${entry}→${ef} "
        fi
      done <<< "${files}"
    done <<< "${src}"
    if [ -n "${bad}" ]; then
      violation "HARD" "utils/marketplace/verticals/$(basename "${m}")" "manifesto de plugin PUBLICÁVEL arrasta fonte de MOAT (adoção/federação/motor do marketplace/grafo — checado pela EXPANSÃO do que o assembler copiaria, não só a string declarada): $(printf '%s' "${bad}" | cut -c1-240). Estreite a declaração — o plugin leva o MOTOR do método, nunca a adoção, a federação nem o SSOT privado."
    fi
  done
}

# ===========================================================================
# REGRA 21 — Grafo (docs/onion/graph.md) sincronizado com a spec-as-code [HARD]
# previne: docs/onion/graph.md desatualizado vs a spec-as-code
#           graph.md é GERADO por graph.sh (actors.yaml + capability + frontmatter).
#           Regenera p/ temp e compara: drift = editou à mão OU mudou a fonte sem
#           regenerar. Espelha check_inventory_sync. Pula gracioso sem jq.
# ===========================================================================
have_py_yaml() { command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1; }

check_graph_sync() {
  local gen="${SCRIPT_DIR}/graph.sh"
  local gfile="${REPO_ROOT}/docs/onion/graph.md"
  [ -f "${gen}" ] || return 0
  # (o gate por jq saiu na F4 das portas: graph.sh deixou de usar jq — a capability vem dos manifestos)
  have_py_yaml || return 0                        # graph.sh usa python+yaml p/ members.yaml → pula gracioso sem eles
  if [ ! -f "${gfile}" ]; then
    violation "HARD" "docs/onion/graph.md" "grafo ausente — rode 'bash .claude/validation/graph.sh --markdown > docs/onion/graph.md'"
    return
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${gfile}" "docs/onion/graph.md" -- bash "${gen}" --markdown &&
     ! diff -q "${gfile}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "docs/onion/graph.md" "$(_drift_tag)grafo desatualizado vs spec-as-code — regenere com '/meta:graph' (bash .claude/validation/graph.sh --markdown > docs/onion/graph.md)"
  fi
  rm -f "${tmp}"
}

# REGRA 38 — Mapa da federação (docs/onion/federation-map.md) sincronizado com members.yaml [HARD]
# previne: mapa da federação driftando de members.yaml
#           GERADO por graph.sh --map (SSOT = members.yaml). Espelha check_graph_sync. Pula sem python+yaml.
check_federation_map_sync() {
  local gen="${SCRIPT_DIR}/graph.sh"
  local mfile="${REPO_ROOT}/docs/onion/federation-map.md"
  local members="${REPO_ROOT}/docs/evolution/federation/members.yaml"
  [ -f "${gen}" ] && [ -f "${members}" ] || return 0
  have_py_yaml || return 0
  if [ ! -f "${mfile}" ]; then
    violation "HARD" "docs/onion/federation-map.md" "mapa ausente — rode 'bash .claude/validation/graph.sh --map > docs/onion/federation-map.md'"
    return
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${mfile}" "docs/onion/federation-map.md" -- bash "${gen}" --map &&
     ! diff -q "${mfile}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "docs/onion/federation-map.md" "$(_drift_tag)mapa da federação desatualizado vs members.yaml — regenere: bash .claude/validation/graph.sh --map > docs/onion/federation-map.md"
  fi
  rm -f "${tmp}"
}

# REGRA 24 — Console da federação (docs/onion/federation-console.html) sincronizado com o SSOT [HARD]
# previne: console da federação publica estado que não bate com o SSOT
#           GERADO por federation-console.sh (members.yaml + CHANGELOG). Espelha check_federation_map_sync.
check_federation_console_sync() {
  local gen="${SCRIPT_DIR}/federation-console.sh"
  local cfile="${REPO_ROOT}/docs/onion/federation-console.html"
  local members="${REPO_ROOT}/docs/evolution/federation/members.yaml"
  [ -f "${gen}" ] && [ -f "${members}" ] || return 0
  have_py_yaml || return 0
  if [ ! -f "${cfile}" ]; then
    violation "HARD" "docs/onion/federation-console.html" "console ausente — rode 'bash .claude/validation/federation-console.sh > docs/onion/federation-console.html'"
    return
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${cfile}" "docs/onion/federation-console.html" -- bash "${gen}" &&
     ! diff -q "${cfile}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "docs/onion/federation-console.html" "$(_drift_tag)console desatualizado vs SSOT — regenere: bash .claude/validation/federation-console.sh > docs/onion/federation-console.html"
  fi
  rm -f "${tmp}"
}

# REGRA 25 — Agent Card A2A do core (docs/onion/agent-card.json) sincronizado com o SSOT [HARD]
# previne: agent-card A2A do core driftando do SSOT — interop mente
#           GERADO por a2a-agent-card.sh (members.yaml, FILTRADO ao core — F2.2 fundação a2a-live).
#           Espelha check_federation_console_sync. Pula sem python+yaml.
check_agent_card_sync() {
  local gen="${SCRIPT_DIR}/a2a-agent-card.sh"
  local cfile="${REPO_ROOT}/docs/onion/agent-card.json"
  local members="${REPO_ROOT}/docs/evolution/federation/members.yaml"
  [ -f "${gen}" ] && [ -f "${members}" ] || return 0
  have_py_yaml || return 0
  if [ ! -f "${cfile}" ]; then
    violation "HARD" "docs/onion/agent-card.json" "agent card ausente — rode 'bash .claude/validation/a2a-agent-card.sh > docs/onion/agent-card.json'"
    return
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${cfile}" "docs/onion/agent-card.json" -- bash "${gen}" &&
     ! diff -q "${cfile}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "docs/onion/agent-card.json" "$(_drift_tag)agent card desatualizado vs SSOT — regenere: bash .claude/validation/a2a-agent-card.sh > docs/onion/agent-card.json"
  fi
  rm -f "${tmp}"
}

# ===========================================================================
# REGRA 28 — Anúncio em staging para membro SEM canal de recepção [SOFT]
# previne: anúncio a um membro sem canal de recepção — entrega no vazio
#   Cada anúncio de 1º nível em docs/evolution/federation/outbox/<membro>/*.md
#   resolve o <membro> em members.yaml; se o membro tem local_path mas esse path
#   NÃO tem docs/evolution/inbound/, o anúncio é ESTRUTURALMENTE não-entregável
#   por essa rota (ex.: marcio-pessoal — adota o MÉTODO, não vendoriza .claude/,
#   por desenho — onion_version: n/a). Achado 2026-07-19: 6 anúncios ficaram dias
#   em staging sem ninguém notar, porque nada cruzava "este membro tem canal?"
#   antes de o /meta:co-announce produzir.
#   SOFT DELIBERADO (nunca HARD): a decisão — dar canal ao membro, ou o
#   co-announce pular membros sem canal — é do maestro, não do lint.
#   Degrade gracioso: sem python3/yaml, membro não resolvido/sem local_path, ou
#   local_path inexistente no filesystem → pula sem falhar.
#   AMPUTAÇÃO 2026-08 (double-firing, revisão das 53 regras): a classe "dir de
#   outbox que não resolve a NENHUM id" saiu daqui — é a MESMA condição da
#   REGRA 46, que já a cobre de forma estritamente mais geral (recursiva, inclui
#   _processed/). Um dir órfão com N anúncios emitia N SOFT aqui + 1 SOFT
#   agregado na 46, para o MESMO fato. A 46 fica dona; esta regra agora só fala
#   de membro que EXISTE em members.yaml mas não tem canal — o que finalmente
#   torna o título "membro SEM canal" literal (antes, a classe removida
#   violava "membro nenhum", não "membro sem canal").
# ===========================================================================
check_outbox_channel_exists() {
  # GATE POR RELEVÂNCIA sob --only — ver o racional em check_role_bundle_sync (mesmo Elenxo).
  if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in */docs/evolution/federation/*) : ;; *) return 0 ;; esac; fi
  local outbox="${REPO_ROOT}/docs/evolution/federation/outbox"
  local members="${REPO_ROOT}/docs/evolution/federation/members.yaml"
  [ -d "${outbox}" ] && [ -f "${members}" ] || return 0
  have_py_yaml || return 0

  # DUAS classes de "anúncio a um membro que EXISTE mas não tem canal" (a classe do
  # dir órfão — que não resolve a NENHUM id — foi amputada em 2026-08: é a REGRA 46,
  # que já a cobre sem repetir violation por arquivo). A 1ª (onion_version n/a) é
  # decidível SÓ COM O REPO — por isso roda no CI. (A 1ª versão desta regra só olhava
  # o filesystem do adotante e era NO-OP no CI: nenhum local_path existe no runner,
  # logo zero membros avaliados — a regra dependia do mesmo ato humano cuja ausência
  # causou o furo original.)
  local member_dir member_id f meta resolved ver local_path pend
  for member_dir in "${outbox}"/*/; do
    [ -d "${member_dir}" ] || continue
    member_id="$(basename "${member_dir}")"

    meta="$(python3 - "${members}" "${member_id}" <<'PY' 2>/dev/null
import sys, yaml
path, mid = sys.argv[1], sys.argv[2]
d = yaml.safe_load(open(path)) or {}
for m in (d.get("members") or []):
    if m.get("id") == mid:
        print("1|%s|%s" % (m.get("onion_version") or "", m.get("local_path") or ""))
        break
else:
    print("0||")
PY
)"
    resolved="${meta%%|*}"; meta="${meta#*|}"
    ver="${meta%%|*}"; local_path="${meta#*|}"

    # Há anúncio de 1º nível aguardando transporte? (_processed/ já foi entregue — não varrer)
    # `_`-prefixado é área reservada (`_processed`, `_archive`), não canal de membro.
    case "${member_id}" in _*) continue ;; esac
    pend=0
    for f in "${member_dir}"*.md; do [ -f "${f}" ] && pend=1 && break; done
    [ "${pend}" -eq 1 ] || continue

    # Dir que NÃO resolve a NENHUM id de members.yaml é órfão — mas "órfão" não é
    # "membro sem canal" (não há membro nenhum aqui). Classe AMPUTADA desta regra
    # em 2026-08 (double-firing: a REGRA 46 já cobre isto, de forma mais geral e
    # SEM repetir 1 violation por arquivo). A 46 é a dona; aqui, silêncio.
    [ "${resolved}" = "1" ] || continue

    # (1) [CI] membro que NÃO vendoriza (onion_version: n/a) não tem doc-bridge por desenho.
    if [ "${ver}" = "n/a" ]; then
      for f in "${member_dir}"*.md; do
        [ -f "${f}" ] || continue
        violation "SOFT" "${f}" "anúncio em staging para '${member_id}', que adota o MÉTODO e NÃO vendoriza (onion_version: n/a) — logo não tem canal inbound/ por desenho; decisão do maestro: dar canal ao membro, ou o /meta:co-announce pular membros sem canal"
      done
      continue
    fi

    # (2) [LOCAL, bônus] membro vendorizado cujo clone existe aqui mas está sem o canal.
    [ -n "${local_path}" ] && [ -d "${local_path}" ] || continue
    [ -d "${local_path}/docs/evolution/inbound" ] && continue
    for f in "${member_dir}"*.md; do
      [ -f "${f}" ] || continue
      violation "SOFT" "${f}" "anúncio em staging para '${member_id}': o clone local existe (${local_path}) mas NÃO tem docs/evolution/inbound/ — canal ausente"
    done
  done
}

# ===========================================================================
# REGRA 50 — Contagens do SITE público sincronizadas com a SSOT [HARD]
# previne: pitch público driftando da SSOT — número que mente para quem não pode conferir
#           O site hardcoda números que a inventory.sh GERA. Sem gate, o pitch
#           público drifta silencioso a cada comando criado — e mente para quem
#           não pode conferir. Achado 2026-07-17 (re-verificação do grafo de
#           identidade): o site exibia 95/96 comandos e 66 KBs; a SSOT dizia
#           97 e 74 — e as três ocorrências divergiam ENTRE SI.
#           Espelha check_claude_md_counts, com duas diferenças deliberadas:
#           (a) checa TODAS as ocorrências (o bug foi valores divergentes entre
#               si no mesmo arquivo — head -1 teria passado);
#           (b) escopo = site/index.html (o PITCH). site/historia/ fica FORA por
#               desenho: a timeline é histórica ("comando nº 95" era verdade
#               quando o /meta:kg nasceu) — gatear história seria forjá-la.
#           Ausente site/ (todo adotante) → no-op gracioso.
# ===========================================================================
check_site_inventory_sync() {
  local site="${REPO_ROOT}/site/index.html"
  local inv_script="${SCRIPT_DIR}/inventory.sh"
  [ -f "${site}" ] || return 0          # sem site → nada a checar (adotante)
  [ -f "${inv_script}" ] || return 0

  local env_out
  env_out="$(bash "${inv_script}" --env 2>/dev/null || true)"
  local truth noun claim
  # noun exibido no site → variável canônica da SSOT
  for pair in "comandos:ONION_COMMANDS_TOTAL" "agentes:ONION_AGENTS_TOTAL" \
              "skills:ONION_SKILLS_TOTAL" "knowledge bases:ONION_KBS_TOTAL"; do
    noun="${pair%%:*}"
    truth="$(echo "${env_out}" | grep "^${pair##*:}=" | cut -d= -f2)"
    [ -n "${truth}" ] || continue
    # (a) prose: "<N> <noun>"  — todas as ocorrências
    while read -r claim; do
      [ -n "${claim}" ] || continue
      [ "${claim}" = "${truth}" ] || violation "HARD" "${site}" \
        "site afirma ${claim} ${noun}, filesystem tem ${truth} — alinhe à SSOT (/meta:inventory)"
    done < <(grep -oiE "[0-9]+ ${noun}" "${site}" 2>/dev/null | grep -oE '^[0-9]+')
    # (b) contador animado: data-n="<N>">0</b><span><noun></span>
    while read -r claim; do
      [ -n "${claim}" ] || continue
      [ "${claim}" = "${truth}" ] || violation "HARD" "${site}" \
        "contador data-n do site afirma ${claim} ${noun}, filesystem tem ${truth} — alinhe à SSOT (/meta:inventory)"
    done < <(grep -oE "data-n=\"[0-9]+\">0</b><span>${noun}</span>" "${site}" 2>/dev/null \
             | grep -oE '[0-9]+' | head -1)
  done
}

# ===========================================================================
# REGRA 9 — Contagens no CLAUDE.md em sincronia com a SSOT [HARD]
# previne: contagens no CLAUDE.md drifta da SSOT do inventário
#           Extrai "N comandos invocáveis", "N agentes", "N skills" do CLAUDE.md
#           e compara com os totais computados por inventory.sh. Impede que a
#           constituição volte a drifar (foi onde o drift 79≠76 vivia).
#   [[fix-must-become-mechanism]] Docstring movido para junto da SUA função em
#   2026-08-03: estava 45 linhas acima, antes do bloco da REGRA 50, e o parser do
#   rules-registry.sh (que associa o 1º `nome() {` após o header) publicava a
#   severidade de check_site_inventory_sync como se fosse a da REGRA 9.
# ===========================================================================
check_claude_md_counts() {
  local claude_md="${REPO_ROOT}/CLAUDE.md"
  local inv_script="${SCRIPT_DIR}/inventory.sh"
  [ -f "${claude_md}" ] || return 0
  [ -f "${inv_script}" ] || return 0

  # Totais canônicos do filesystem
  local env_out
  env_out="$(bash "${inv_script}" --env 2>/dev/null || true)"

  # Checa TODAS as ocorrências de cada padrão — não só a 1a ('head -1' escondia
  # divergência ENTRE ocorrências no mesmo arquivo, o mesmo modo-de-falha que a
  # REGRA 50 (irmã, site/index.html) já trata corretamente. Formato do trio:
  # '<padrão no CLAUDE.md>:<var ONION_*_TOTAL>:<substantivo na mensagem>'.
  local truth noun pattern rest truth_var claim
  for trio in "comandos invocáveis:ONION_COMMANDS_TOTAL:comandos" \
              "agentes:ONION_AGENTS_TOTAL:agentes" \
              "skills:ONION_SKILLS_TOTAL:skills"; do
    pattern="${trio%%:*}"
    rest="${trio#*:}"
    truth_var="${rest%%:*}"
    noun="${rest#*:}"
    truth="$(echo "${env_out}" | grep "^${truth_var}=" | cut -d= -f2)"
    [ -n "${truth}" ] || continue
    while read -r claim; do
      [ -n "${claim}" ] || continue
      [ "${claim}" = "${truth}" ] || violation "HARD" "${claude_md}" \
        "CLAUDE.md afirma ${claim} ${noun}, filesystem tem ${truth} — alinhe à SSOT (/meta:inventory)"
    done < <(grep -oE "[0-9]+ ${pattern}" "${claude_md}" | grep -oE '^[0-9]+')
  done
}

# ===========================================================================
# REGRA 10 — SDAAL: sem chamada direta a provider no consumidor [HARD]
# previne: consumidor chamando o provider direto, furando a abstração SDAAL
#            Comandos/agentes devem operar via abstração (taskManager.*),
#            não chamar o MCP/SDK do provider direto nem usar var de roteamento
#            específica. Provider-specific só vive em adapters/ e nos
#            especialistas. (integrations.md §9 — API-first, agnóstico)
# ===========================================================================
check_no_direct_provider_calls() {
  # Padrão de chamada direta a provider (não confundir com menção a @agente)
  # `mcp_zoho_` entrou em 2026-09-30 com o adapter: a Zoho NÃO tem MCP nativo para Projects, mas há
  # de terceiros — guarda que não nomeia o provider novo nasce cega justamente para o caminho que
  # alguém tentaria por não existir o oficial.
  local pattern='mcp_ClickUp_|mcp_clickup-mcp-server_|clickup_mcp\.|mcp_asana_|mcp_jira_|mcp_zoho_|CLICKUP_TASK_ID'

  while IFS= read -r -d '' file; do
    # Allowlist: onde provider-specific é legítimo
    case "${file}" in
      */utils/task-manager/adapters/*) continue ;;
      */utils/forge/adapters/*)        continue ;;
      */agents/development/clickup-specialist.md) continue ;;
    esac

    if grep -qE "${pattern}" "${file}"; then
      local lines
      lines=$(grep -nE "${pattern}" "${file}" | head -3 | sed 's/^/      /')
      violation "HARD" "${file}" "chamada direta a provider (use taskManager.* via adapter — SDAAL §9). Ocorrências:
${lines}"
    fi
  done < <(
    _find "${CLAUDE_DIR}/commands" "${CLAUDE_DIR}/agents" -name "*.md" -print0 2>/dev/null
  )
  # .github/workflows também é CONSUMIDOR (E_LINT_NAO_ENXERGA_WORKFLOWS, Onda 8 2026-09-01):
  # um step de Actions é shell puro — chamada direta a provider ali é a MESMA dívida SDAAL,
  # e ficava invisível porque o _find só via .claude/. Workflows não têm allowlist de adapter.
  while IFS= read -r -d '' file; do
    if grep -qE "${pattern}" "${file}"; then
      local wlines
      wlines=$(grep -nE "${pattern}" "${file}" | head -3 | sed 's/^/      /')
      violation "HARD" "${file}" "chamada direta a provider em WORKFLOW (use a peça executável do adapter — SDAAL §9). Ocorrências:
${wlines}"
    fi
  done < <(
    _find "${REPO_ROOT}/.github/workflows" -name "*.yml" -print0 2>/dev/null
  )
}

# ===========================================================================
# REGRA 11 — Método de abstração usado no consumidor deve existir na interface [HARD]
# previne: consumidor chama método de abstração que não existe na interface
#            Pega método agnóstico INVENTADO (ex.: taskManager.getTaskList(...)
#            quando o canônico é searchTasks). Ancora em ".<metodo>(" — acessos a
#            propriedade (taskManager.provider, .isConfigured) não têm paren e não
#            são checados. A Regra 10 (anti-MCP) não vê isto: já está agnóstico.
# ===========================================================================
check_abstraction_methods_exist() {
  local tm_iface="${CLAUDE_DIR}/utils/task-manager/interface.md"
  local forge_iface="${CLAUDE_DIR}/utils/forge/interface.md"
  [ -f "${tm_iface}" ] || return 0
  [ -f "${forge_iface}" ] || return 0

  # Conjunto canônico de métodos (assinaturas "  metodo(" nas interfaces)
  local methods
  methods=$(grep -hoE '^[[:space:]]+[a-zA-Z]+\(' "${tm_iface}" "${forge_iface}" 2>/dev/null \
    | tr -d ' (' | sort -u)
  [ -n "${methods}" ] || return 0

  while IFS= read -r -d '' file; do
    # Allowlist: adapters e especialistas podem usar pseudocódigo específico
    case "${file}" in
      */utils/*/adapters/*) continue ;;
      */agents/development/clickup-specialist.md) continue ;;
      */agents/development/jira-specialist.md)    continue ;;
      */commands/common/templates/*) continue ;;
    esac

    # Extrai chamadas (taskManager|tm|forge).<metodo>( e valida cada método
    local m
    while IFS= read -r m; do
      [ -z "${m}" ] && continue
      if ! grep -qx "${m}" <<< "${methods}"; then
        local where
        where=$(grep -nE "(taskManager|tm|forge)\.${m}\(" "${file}" | head -2 | sed 's/^/      /')
        violation "HARD" "${file}" "método de abstração inexistente na interface: '${m}()' (use um método de ITaskManager/IForge — ex.: searchTasks). Ocorrências:
${where}"
      fi
    done < <(grep -hoE '(taskManager|tm|forge)\.[a-zA-Z]+\(' "${file}" 2>/dev/null \
              | sed -E 's/.*\.([a-zA-Z]+)\(/\1/' | sort -u)
  done < <(_find "${CLAUDE_DIR}/commands" "${CLAUDE_DIR}/agents" -name "*.md" -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 12 — Nomes de tool de agente válidos no Claude Code [HARD]
# previne: agente declara uma tool inexistente no Claude Code
#   Cursor-style (read_file, run_terminal_cmd, …) [HARD] — sem ferramentas;
#   MCP underscore único (mcp_<Server>_…) [HARD] — formato é mcp__server__tool
#   MCP de PROVIDER de task/forge no tools: [HARD] — pega tanto a forma idiomática
#     (mcp__clickup__, mcp__github__ — o que um criador escreveria à mão) quanto a
#     forma gerenciada deste harness (mcp__claude_ai_Atlassian__, mcp__claude_ai_Asana__…).
#     Viola SDAAL/API-first: providers vão via taskManager.*/forge.* (adapter), não
#     declarados num agente novo. Só adapters e especialistas (clickup/jira-specialist)
#     podem (integrations §9). Escopado ao frontmatter tools: → não pega exemplo RUIM em prosa.
# ===========================================================================
check_agent_tool_names() {
  local CURSOR='read_file|write|search_replace|run_terminal_cmd|codebase_search|grep|glob_file_search|list_dir|web_search|todo_write|read_lints|update_memory'
  while IFS= read -r -d '' agent; do
    while IFS= read -r tool; do
      [ -z "${tool}" ] && continue
      if grep -qE "^(${CURSOR})$" <<< "${tool}"; then
        violation "HARD" "${agent}" "tool name estilo-Cursor: '${tool}' — use nome nativo do Claude Code (Read/Write/Edit/Bash/Grep/Glob/WebSearch/WebFetch/TodoWrite)"
      elif grep -qE '^mcp_[A-Za-z]' <<< "${tool}" && ! grep -qE '^mcp__' <<< "${tool}"; then
        violation "HARD" "${agent}" "tool MCP em formato inválido: '${tool}' — Claude Code usa 'mcp__<server>__<tool>' (duplo underscore)"
      elif grep -qiE '^mcp__(claude_ai_)?(clickup|jira|atlassian|asana|linear|github|gitlab|bitbucket)__' <<< "${tool}"; then
        case "${agent}" in
          */clickup-specialist.md|*/jira-specialist.md) : ;;   # especialistas de provider podem
          *) violation "HARD" "${agent}" "tool MCP de provider direto no frontmatter: '${tool}' — providers de task/forge vão via adapter SDAAL (taskManager.*/forge.*), não mcp__<provider>__* (integrations §9; só adapters/especialistas)" ;;
        esac
      fi
    done < <(awk '
      # Escopa ao 1º bloco de frontmatter (---...---); ignora exemplos no corpo.
      /^---[[:space:]]*$/ { fmcount++; next }
      fmcount!=1 { next }
      /^tools:[[:space:]]*\[/ {
        s=$0; sub(/^tools:[[:space:]]*\[/,"",s); sub(/\].*$/,"",s);
        n=split(s,a,","); for(i=1;i<=n;i++){ gsub(/[[:space:]"]/,"",a[i]); if(a[i]!="") print a[i] } next
      }
      /^tools:/ {
        rest=$0; sub(/^tools:[[:space:]]*/,"",rest); sub(/[[:space:]]*#.*$/,"",rest);
        if (rest=="") { inblk=1; next }
        n=split(rest,a,","); for(i=1;i<=n;i++){ gsub(/[[:space:]"]/,"",a[i]); if(a[i]!="") print a[i] } next
      }
      inblk && /^[^[:space:]#]/ { inblk=0 }
      inblk && /^[[:space:]]*-/ { t=$0; sub(/^[[:space:]]*-[[:space:]]*/,"",t); sub(/[[:space:]#].*$/,"",t); if(t!="") print t }
    ' "${agent}")
  done < <(_find "${CLAUDE_DIR}/agents" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 13 — Templates canônicos devem ser dialeto-puro [HARD]
# previne: template canônico contaminado com dialeto não-canônico
#   Templates em commands/common/templates/ são copiados verbatim ao criar
#   agentes/comandos; qualquer nome de tool estilo-Cursor [HARD] ou MCP
#   underscore-único [HARD] aqui re-propaga o bug para toda nova orquestração.
#   Cobre tokens distintivos em QUALQUER lugar do template (não só frontmatter,
#   pois o template demonstra YAML no corpo). 'write'/'grep' ficam de fora por
#   ambiguidade com prosa/shell — no frontmatter real a REGRA 12 os pega.
# ===========================================================================
check_template_dialect() {
  local CURSOR='read_file|search_replace|run_terminal_cmd|codebase_search|glob_file_search|list_dir|web_search|todo_write|read_lints|update_memory|edit_file|edit_notebook|MultiEdit'
  local tdir="${CLAUDE_DIR}/commands/common/templates"
  [ -d "${tdir}" ] || return 0
  while IFS= read -r -d '' tpl; do
    while IFS= read -r tok; do
      [ -n "${tok}" ] && violation "HARD" "${tpl}" "dialeto Cursor no template: '${tok}' — copiado verbatim; use nome nativo (Read/Write/Edit/Bash/Grep/Glob/WebSearch/WebFetch/TodoWrite)"
    done < <(grep -hoE "\\b(${CURSOR})\\b" "${tpl}" 2>/dev/null | sort -u)
    while IFS= read -r m; do
      [ -n "${m}" ] && violation "HARD" "${tpl}" "MCP em formato Cursor no template: '${m}' — use 'mcp__<server>__<tool>' (duplo underscore)"
    done < <(grep -hoE 'mcp_[A-Za-z][A-Za-z_]*' "${tpl}" 2>/dev/null | grep -vE '^mcp__' | sort -u)
  done < <(_find "${tdir}" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 14 — Meta-specs (autoridade L0) sem dialeto Cursor em exemplos [HARD]
# previne: exemplo de meta-spec L0 com dialeto Cursor
#   docs/meta-specs/ define o formato canônico que template e creator-agents
#   espelham. Token Cursor declarado como ITEM DE LISTA YAML (- token) [HARD]
#   e MCP underscore-único [HARD]. Tokens em prosa/blockquote (a lista de
#   PROIBIÇÃO que cita os nomes de propósito) NÃO disparam.
# ===========================================================================
check_metaspec_dialect() {
  local CURSOR='read_file|search_replace|run_terminal_cmd|codebase_search|glob_file_search|list_dir|web_search|todo_write|read_lints|update_memory|edit_file|edit_notebook|MultiEdit'
  # Raiz ABSOLUTA — era `docs/meta-specs` relativo, a ÚNICA das 53 regras assim. Como o
  # `[ -d ]` resolve contra o CWD, rodar o lint de qualquer outro diretório fazia a guarda
  # retornar 0 e EVAPORAR em silêncio (medido 2026-08-03: do repo root acusa 1 violação; de
  # /tmp, zero — mesma guarda, mesmo repo, mesma violação presente). Mesma classe do bug da
  # REGRA 47: a guarda não falha, ela deixa de existir. Achado ao escrever a fixture dela —
  # a regra não tinha teste, e por isso o furo viveu invisível.
  local mdir="${REPO_ROOT}/docs/meta-specs"
  [ -d "${mdir}" ] || return 0
  while IFS= read -r -d '' spec; do
    while IFS= read -r tok; do
      [ -n "${tok}" ] && violation "HARD" "${spec}" "dialeto Cursor em exemplo de tools: '${tok}' — use nome nativo (Read/Write/Edit/Bash/Grep/Glob/WebSearch/WebFetch/TodoWrite)"
    done < <(grep -hE "^[[:space:]]*-[[:space:]]+(${CURSOR})([[:space:]#].*)?$" "${spec}" 2>/dev/null | sed -E "s/^[[:space:]]*-[[:space:]]+//; s/[[:space:]#].*$//" | sort -u)
    while IFS= read -r m; do
      [ -n "${m}" ] && violation "HARD" "${spec}" "MCP em formato Cursor: '${m}' — use 'mcp__<server>__<tool>' (duplo underscore)"
    done < <(grep -hoE 'mcp_[A-Za-z][A-Za-z_]*' "${spec}" 2>/dev/null | grep -vE '^mcp__' | sort -u)
  done < <(_find "${mdir}" -name "*.md" -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 15 — Frescor de contexto de domínio: carimbo de atualização [SOFT]
# previne: contexto de domínio sem carimbo de atualização — frescor incerto
#   Cada arquivo POPULADO de docs/*-context/ (exclui README/index) deve carregar
#   um carimbo de frescor ('Última Atualização' ou 'updated:'/'date:'). Habilita a
#   fase Manage (/meta:context-freshness): sem carimbo não há como auditar staleness.
#   No framework os contextos são templates (só README) → no-op. A idade (>18 meses)
#   é avaliada pelo comando LLM, não pelo lint determinístico (que seria
#   não-reproduzível no tempo). Aqui exigimos apenas a PRESENÇA do carimbo.
# ===========================================================================
check_context_freshness_stamp() {
  local ctx base
  for ctx in business-context technical-context compliance-context; do
    base="${REPO_ROOT}/docs/${ctx}"
    [ -d "${base}" ] || continue
    while IFS= read -r -d '' f; do
      # Casa pelo radical ASCII 'Atualiza' (sem -i): robusto a locale C (case-fold de
      # 'Ú' multibyte) e a NBSP/espaço duplo entre as palavras. Frontmatter via âncora.
      if ! grep -qE 'Atualiza|^[Uu]pdated:|^[Dd]ate:' "${f}"; then
        violation "SOFT" "${f}" "contexto de domínio sem carimbo de frescor ('Última Atualização'/'updated:') — exigido pela fase Manage (/meta:context-freshness)"
      fi
    done < <(_find "${base}" -name "*.md" ! -iname "readme.md" ! -iname "index.md" -print0 2>/dev/null)
  done
}


# ===========================================================================
# REGRA 83 — Id de modelo VERSIONADO só na SSOT declarada [HARD]
# previne: versão literal de modelo espalhada por config, que caduca sem aviso
#   CONTRA-FLUXO DO PORTE (2026-09-16). Esta REGRA não nasceu aqui: nasceu no porte
#   Codex, e o core não a tinha. Lá, `model = "gpt-5.4"` estava fixado em `config.toml`
#   e em 47 agentes; quando a OpenAI mudou o lineup, o `@onion` PAROU DE INICIAR — o
#   modelo do perfil não existia mais para a conta. A REGRA 3 (Campo model: restrito à
#   allowlist sonnet|opus|haiku|fable) cobre o frontmatter de comando/agente e resolveria
#   o caso se ele fosse `model:` em markdown; ela NÃO enxerga `model =` em TOML, nem
#   `"model":` num payload JSON, nem uma variável de workflow. O buraco só apareceu porque
#   existe um substrato diferente para pisar nele — é literalmente o que uma prova de
#   portabilidade serve para fazer.
#
#   O QUE ELA COBRA: id de modelo com VERSÃO (claude-sonnet-5, gpt-5.4, gemini-3-1…) em
#   arquivo de CONFIGURAÇÃO/EXECUÇÃO da superfície que viaja, fora das SSOTs declaradas.
#   O que NÃO cobra, e a fronteira é deliberada:
#     · PROSA/KB que documenta o panorama de modelos (agent-orchestration.md cita 24 —
#       é documentação de catálogo de terceiro, não configuração nossa; frescor dali é
#       assunto da REGRA 42 (Gate de FRESCOR DOUTRINÁRIO, com catraca));
#     · COMENTÁRIO (`#`) — registro histórico de medição não é pin;
#     · FIXTURE de bancada — dado de teste precisa do literal para testar o literal.
#   Sem esses três recortes a guarda acusaria 5 sítios legítimos e 1 real, e guarda que
#   grita no inócuo ensina a ser ignorada.
#
#   SSOTs DECLARADAS (o literal PODE viver aqui, e só aqui):
#     · .claude/settings.json → fallbackModel  (projeção da escada; REGRA 70)
#     · env REVIEW_MODEL nos workflows de review (uma chave, lida pelas chamadas)
# ===========================================================================
check_model_version_fora_da_ssot() {
  local f hit n
  while IFS= read -r f; do
    case "${f}" in
      */fixtures/*|*lint-selftest.sh|*review-verdict.sh) continue ;;
      */settings.json) continue ;;   # SSOT declarada (fallbackModel, REGRA 70)
    esac
    # ⚠️ A VARIÁVEL DO `read` TEM DE SER A MESMA DO CORPO. Medido 2026-09-16: o rename que curou
    # a REGRA 60 (Identificador de código em INGLÊS) trocou o corpo e ESQUECEU o `read`, e sob
    # `set -u` o lint MORREU nesta linha — em silêncio para quem só olhava o sumário, porque a
    # morte aconteceu no meio e as guardas seguintes nem rodaram. A bancada pegou; o olho, não.
    while IFS= read -r hit; do
      n="${hit%%:*}"; hit="${hit#*:}"
      # ⚠️ SEM PIPE NOS FILTROS, e a razão é medida: `printf "$x" | grep -q P && continue` sob
      # `pipefail` é a classe `pipefail-epipe-early-closer` — o `grep -q` fecha cedo, o `printf`
      # leva EPIPE, o status do pipeline vira 141 e o `&& continue` NÃO DISPARA. O filtro existe,
      # parece correto, e não filtra nada: os dois casos de falso-positivo da bancada reprovaram
      # exatamente assim. Casamento de padrão do próprio bash não abre processo nem pipe.
      # comentário (shell/yaml/toml) não é configuração — é registro histórico de medição
      case "${hit}" in [[:space:]]*\#*|\#*) continue ;; esac
      # a própria declaração da SSOT é o lugar onde o literal DEVE morar
      case "${hit}" in *REVIEW_MODEL*:*) continue ;; esac
      violation "HARD" "${f#"${REPO_ROOT}/"}:${n}" "REGRA 83 (Id de modelo VERSIONADO só na SSOT declarada): versão literal de modelo em configuração, fora da SSOT — ela caduca sem aviso e o agente PARA DE INICIAR quando o lineup muda (medido no porte Codex, 2026-09-16). Aponte para a SSOT (env REVIEW_MODEL / fallbackModel) em vez de repetir o literal."
      # ⚠️ O PADRÃO FOI CALIBRADO CONTRA AS FORMAS REAIS, e a 1ª redação não casava NENHUMA.
      # Ela exigia dois grupos numéricos (`-[a-z0-9]+-?[0-9]+`) e morria em `gpt-5.4`, porque ali
      # o segundo grupo é `.4`, não `-4`. A bancada pegou — com a guarda escrita, plugada e
      # "verde", que é o pior estado possível: cobertura declarada e nula. Formas que ela PRECISA
      # casar, todas medidas neste repo: gpt-5.4 · claude-sonnet-5 · claude-opus-5 ·
      # claude-fable-5-1 · claude-haiku-4-5-20251001 · "model":"..." em payload JSON.
    done < <(grep -nE '(model|MODEL)[^A-Za-z0-9]{0,6}[:=][^A-Za-z]{0,6}"?(claude|gpt|gemini|llama)-[a-z0-9.-]*[0-9]' "${f}" || true)
  # ⚠️ `_find`, NUNCA `find` cru — e isto custou uma reprovação da bancada. O helper poda
  # `.claude/worktrees/` (worktrees git locais, gitignored) e respeita `--only`; um `find` cru
  # varre os worktrees e acusa o LINT DE OUTRA BRANCH como se fosse artefato deste repo. O
  # próprio `_find` documenta essa poda em dez linhas, e eu a reintroduzi ao duplicar a varredura
  # em vez de reusar o helper. Guarda nova que abre sua própria varredura herda zero calibração.
  done < <(_find "${REPO_ROOT}/.claude" "${REPO_ROOT}/.github/workflows" -type f \
             \( -name '*.toml' -o -name '*.json' -o -name '*.yml' -o -name '*.yaml' -o -name '*.sh' \) -print 2>/dev/null || true)
}


# ===========================================================================
# REGRA 87 — PR que EDITA um `.kg.yaml` enxergou os `confirmed` dele [SOFT]
# previne: propor contra o próprio corpus — o defeito medido em 2026-09-19
#   Em 2026-09-18 uma proposta de desenho foi ao maestro, foi SELADA, e caiu na passada
#   adversarial do dia seguinte contra DOIS nós `confirmed` do arquivo que estava sendo
#   editado — um deles tier 9 e textual ("não deve desenhar nada que dependa de opt-in
#   COMO SALVAGUARDA"), o outro registrando o desenho proposto como JÁ REFUTADO. O hook
#   da perna de leitura existia para impedir isso e não disparou (era matcher `Read`, e o
#   trabalho passou por bash — 95,3% da superfície real, medido em 19.084 chamadas).
#
#   O hook foi curado. Esta regra é a SEGUNDA CAMADA, e ela existe porque a primeira avisa
#   no meio de 16.338 chamadas de shell: um aviso ali tem chance real de passar despercebido.
#   Aqui o sinal chega no PR, onde a proposta já está escrita e ainda dá tempo de voltar.
#
# ⚠️ SOFT, E A RAZÃO É DECLARADA, não timidez: esta guarda foi desenhada HORAS depois do
#   incidente que ela endereça, e o registro do próprio achado diz que mexer às pressas num
#   mecanismo logo após um incidente é como o incidente. SOFT dá a ela um ciclo de uso real
#   antes de ganhar dente. O gatilho para promover a HARD: alguém reincidir na classe COM
#   este aviso na tela — aí o aviso provou ser insuficiente, e não antes.
#   (E a doutrina desta casa: "nada disso nasce bloqueando — um gate que impede trabalho é
#   contornado com --no-verify na primeira sexta-feira, e aí se perde o mecanismo E a
#   informação".)
check_kg_edit_saw_confirmed() {
  local base; base="$(git -C "${REPO_ROOT}" merge-base HEAD origin/main 2>/dev/null || true)"
  [ -n "${base}" ] || return 0            # sem base comparável: não há o que julgar
  local _r87_graphs
  _r87_graphs="$(git -C "${REPO_ROOT}" diff --name-only "${base}" HEAD -- '*.kg.yaml' 2>/dev/null \
             | grep -v '/fixtures/' || true)"
  [ -n "${_r87_graphs}" ] || return 0     # PR não toca grafo: SEM-OBJETO, e silêncio é correto

  local _r87_slug _r87_art
  _r87_slug="$(git -C "${REPO_ROOT}" branch --show-current 2>/dev/null | tr '/' '-' || true)"
  _r87_art="${REPO_ROOT}/docs/evolution/review/${_r87_slug}.md"
  [ -f "${_r87_art}" ] || return 0        # sem resíduo: quem cobra é a REGRA 56, não esta

  # ⚠️ "CITOU ALGUM DOS DE MAIOR IMPACTO", NUNCA "CITOU TODOS" — e a 1ª redação exigia TODOS, o que
  # a tornava INSATISFAZÍVEL. Medido em 2026-09-19 sobre os 98 grafos versionados (sem fixtures):
  # mediana 9 nós `confirmed` de impacto>=4 por grafo, 43 grafos com MAIS DE 10, e o pior com 236.
  # Ela reprovava até o PR que a introduziu (38 nós). Um SOFT permanentemente vermelho não é sinal —
  # é fundo, e é exatamente a patologia que este PR alega estar curando no hook.
  # A pergunta satisfazível é outra: *você olhou ALGUM dos de maior impacto?* Citar zero dos três
  # mais pesados de um grafo que você acabou de editar é o sinal real — foi o caso do incidente.
  local _r87_g _r87_top _r87_i _r87_hit _r87_silent="" _r87_files=""
  while IFS= read -r _r87_g; do
    [ -n "${_r87_g}" ] || continue
    _r87_top="$(LC_ALL=C awk -F': ' '
        /^  - id:/         { id=$2; imp=0; conf=0 }
        /^    impact:/     { imp=$2+0 }
        /^    status: confirmed/ { conf=1 }
        (conf==1 && imp>=4 && id!="") { print imp"\t"id; id="" }
      ' "${REPO_ROOT}/${_r87_g}" 2>/dev/null | LC_ALL=C sort -rn -k1,1 | cut -f2 | sed -n '1,3p' || true)"
    [ -n "${_r87_top}" ] || continue      # grafo sem `confirmed` de peso: nada a cobrar
    _r87_hit=0
    while IFS= read -r _r87_i; do
      [ -n "${_r87_i}" ] || continue
      LC_ALL=C grep -qF "${_r87_i}" "${_r87_art}" 2>/dev/null && { _r87_hit=1; break; }
    done <<< "${_r87_top}"
    if [ "${_r87_hit}" -eq 0 ]; then
      _r87_files="${_r87_files}${_r87_g} "
      [ -z "${_r87_silent}" ] && _r87_silent="$(printf '%s' "${_r87_top}" | tr '\n' ' ')"
    fi
  done <<< "${_r87_graphs}"

  if [ -n "${_r87_files}" ]; then
    violation "SOFT" "docs/evolution/review/${_r87_slug}.md" \
      "[kg-edit-confirmed] o PR edita ${_r87_files% } e o resíduo não cita NENHUM dos \`confirmed\` de maior impacto desse(s) arquivo(s) (os 3 do topo: ${_r87_silent% }) — não é erro por si, mas foi EXATAMENTE assim que uma proposta selada caiu em 2026-09-19: ela contrariava dois \`confirmed\` do arquivo que estava editando. Basta conferir se algum deles já responde (ou já refuta) o que você propõe."
  fi
}

# ===========================================================================
# REGRA 84 — Índice de leitura do KG em sincronia com os traces [HARD]
# previne: o hook da perna de leitura mentir POR OMISSÃO
#   `docs/onion/kg-read-index.tsv` é PROJEÇÃO GERADA de todos os `trace:` do corpus, e é o
#   que o hook `kg-read-leg.sh` consulta em 8 ms (gerar custa 7.722 ms — por isso é índice
#   commitado, e não varredura ao vivo). Um índice defasado não faz o hook gritar errado:
#   faz ele FICAR CALADO sobre um nó que existe. E calado é indistinguível de "não há grafo",
#   que é exatamente o fail-open que a perna de leitura foi ligada para curar.
#   Nó novo com `trace:` sem regenerar o índice = a perna de leitura nasce cega para ele.
# ===========================================================================
check_kg_read_index_sync() {
  local idx="${REPO_ROOT}/docs/onion/kg-read-index.tsv"
  local gen="${SCRIPT_DIR}/kg-trace.sh"
  [ -f "${gen}" ] || return 0
  # ⚠️ A AUSÊNCIA SÓ É JULGADA DEPOIS DO GERADOR (2026-10-24, troca para o `resolved_targets` da kg-ssot 4.25.1).
  # Antes ela vinha primeiro, e o dia 1 do adotante passava só por acaso: o resolvedor antigo, sem grafo
  # rastreado, imprimia "(nenhum .kg.yaml rastreado — nada a verificar)" no STDOUT com rc 0, e essa frase virava
  # o índice do adotante. Com o produto, que não escreve prosa no stdout, o adotante nasceu sem índice e a regra
  # deu HARD de AUSENTE num estado legítimo (adopter-shape (b) no CI). Agora: corpus sem trace de arquivo, sem
  # índice ou com índice vazio, é SOFT; índice com linhas e gerador sem nenhuma é DIVERGÊNCIA, julgada abaixo.
  # ⚠️ O `2>/dev/null || true` DA 1a VERSAO COLAPSAVA DOIS MUNDOS, e o preco foi medido em 2026-09-24
  # adotando um repo novo: o gate do adotante BARROU O PRIMEIRO COMMIT dele por este HARD. A causa nao
  # era defeito nenhum do adotante — o corpus dele tem UM grafo (a semente da adocao) cujo `trace:` e
  # PROSA, e prosa e LEGITIMA pelo contrato do proprio resolvedor (o kg-trace-resolve.sh, removido em 2026-10-24; hoje o `not_path` do kg_trace.py, que julga a REGRA 55: "nao
  # parece caminho → nome solto, chave de config, comando, prosa. `trace:` aceita mais que arquivo").
  # Indice vazio ali e o estado NORMAL do dia 1, nao falha de ambiente.
  # E o gerador JA DISTINGUE os dois casos: sai 3 com "indice VAZIO (parser leu 0 nos com trace
  # resolvivel)" quando o corpus legitimamente nao tem trace de arquivo, e outro rc quando quebra.
  # Quem nao lia era esta guarda — ela jogava fora o rc E o stderr e chamava tudo de gerador quebrado.
  # E o modo-de-falha que a propria doutrina de adocao nomeia: gate que nasce reprovando o adotante no
  # dia 1 acaba DESLIGADO, e ai nenhuma regra vale.
  local new_index gen_err gen_rc=0 _diverge=0
  # A CURA DITA NA RECUSA (SAC-1049): o comando exato e copiável, tal como o adotante o roda da raiz, com o `git add`.
  # Só vale onde regenerar CURA: no AUSENTE e no DEFASADO com o gerador devolvendo linhas. No ramo `_diverge` (gerador sem
  # trace nenhum e índice com linhas) regenerar sai rc 3 e deixa o índice intacto, e a mensagem diz isso (achado 1 do
  # refutador isolado). No regime postmerge o PR não regenera: o DEFASADO só informa e o AUSENTE manda restaurar o blob da main.
  local _r84_cmd='bash .claude/validation/kg-trace.sh . --emit-index --out docs/onion/kg-read-index.tsv && git add docs/onion/kg-read-index.tsv'
  local _r84_atomic='(escreve em temporário e só troca o índice com rc 0; redirecionar com > o esvaziaria antes de um erro)'
  gen_err="$(mktemp)"
  new_index="$(bash "${gen}" "${REPO_ROOT}" --emit-index 2>"${gen_err}")" || gen_rc=$?
  if [ -z "${new_index}" ]; then
    # `grep -F` com termo ASCII: o hook roda em locale C e acento nao casa classe multibyte (licao
    # `bancada-mede-no-locale-do-hook`). "VAZIO" e "resolv" bastam e sao ASCII.
    if [ "${gen_rc}" -eq 2 ] && { grep -qF 'kg_trace.py ausente' "${gen_err}" || grep -qF 'resolved_targets' "${gen_err}"; }; then
      # Desde a kg-ssot 4.25.1 o gerador é o `resolved_targets` do PRODUTO. Vendor ausente (perfil `gate`) ou
      # anterior à 4.25.1 (JSON sem o campo) não tem gerador, e isso é dito como não-julgado, nunca como defasado.
      violation "SOFT" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): [kg-read-index/NAO-JULGOU] o gerador é o \`resolved_targets\` do kg_trace.py do vendor kg-ssot >= 4.25.1, perfil completo, e ele está ausente ou é anterior — ESTA REGRA NÃO VERIFICOU o índice. Suba o vendor (/meta:adopt --update)."
    elif [ "${gen_rc}" -eq 3 ] && grep -qF 'VAZIO' "${gen_err}" && grep -qF 'resolv' "${gen_err}" && [ -s "${idx}" ]; then
      # O gerador não acha nenhum trace e o índice commitado tem linhas: não é o dia 1, é divergência (os traces
      # sumiram, ou o commit é por pathspec e o índice do git é parcial). O veredito é o do diff, abaixo.
      _diverge=1
    elif [ "${gen_rc}" -eq 3 ] && grep -qF 'VAZIO' "${gen_err}" && grep -qF 'resolv' "${gen_err}"; then
      violation "SOFT" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): [kg-read-index/CORPUS-SEM-TRACE-DE-ARQUIVO] o corpus nao tem NENHUM nó cujo \`trace:\` resolva para arquivo — índice vazio LEGÍTIMO (é o dia 1 de todo adotante: a semente da adoção tem trace em prosa, e prosa é válida). A perna de leitura nada tem a indexar ainda; ela liga sozinha quando o primeiro nó com trace de ARQUIVO nascer. Nada a corrigir."
    else
      violation "HARD" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): o gerador devolveu vazio SEM declarar corpus-sem-trace (rc=${gen_rc}) — isto é falha de ambiente ou parser, não estado legítimo. NÃO regenere por cima (sobrescreveria o índice bom). stderr: $(head -c 200 "${gen_err}" | tr '\n' ' ')"
    fi
    [ "${_diverge}" -eq 1 ] || { rm -f "${gen_err}"; return; }
  fi
  rm -f "${gen_err}"
  if [ ! -f "${idx}" ]; then
    if [ "${PROJECTION_MODE:-}" = postmerge ]; then
      # no postmerge o PR não regenera projeção (REGRA 124); restaurar o blob da main ela aceita (achado da 3ª passada)
      violation "HARD" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): índice AUSENTE — o hook da perna de leitura fica calado para o corpus inteiro. Neste repo a projeção é do escritor pós-merge e o PR não a regenera. Se a main também não tem o índice, a cura é do escritor pós-merge ou de quem opera a main, não deste PR. Se tem, restaure só esse caminho, da raiz do repo (a REGRA 124 aceita o blob igual ao da main): git fetch origin main && git checkout FETCH_HEAD -- docs/onion/kg-read-index.tsv"
    else
      violation "HARD" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): índice AUSENTE — o hook da perna de leitura fica calado para o corpus inteiro. CURA: o índice é projeção GERADA; não use --no-verify, gere da raiz do repo e estagie: ${_r84_cmd} ${_r84_atomic}."
    fi
    return
  fi
  if ! printf '%s\n' "${new_index}" | LC_ALL=C diff -q - "${idx}" >/dev/null 2>&1; then
    # ⚠️ COMMIT COM PATHSPEC NÃO PODE SER JULGADO AQUI — sinal de campo de um adotante hub,
    # 2026-10-02, com causa VERIFICADA por ele: `git commit -- <pathspec>` monta um índice
    # TEMPORÁRIO só com os caminhos do pathspec. O hook roda o lint sob esse índice, e o
    # `kg-trace.sh --emit-index` enumera o corpus por `git ls-files` — então todo `.kg.yaml`
    # novo que ficou FORA do pathspec desaparece do corpus, o índice gerado fica menor que o
    # commitado, e a regra acusa DEFASADO. Ele mediu 4 de 4 tentativas reprovando com pathspec e
    # passando num commit único. O lint rodado à mão dava 0 HARD — ou seja, a guarda contradizia o
    # lint sobre o MESMO repo, e a mensagem mandava "regenere", que é a ação ERRADA: regenerar sob
    # índice parcial ENCURTARIA o índice bom.
    # A cura é a cláusula 4 da doutrina de guardas: quando ela não pode julgar, DECLARA que não sabe
    # — nunca acusa. E o idioma de detecção já existia neste repo, no auto-fix de plugins do
    # `.githooks/pre-commit` ("commit por pathspec usa índice temporário"); o que faltava era este
    # caminho usá-lo.
    # ⚠️ TETO DECLARADO (F4 do Elenxo): esta isenção é mais LARGA que a causa medida. A causa é índice
    # PARCIAL — o grafo novo desaparece, logo o índice gerado é SUBCONJUNTO do commitado. A isenção,
    # porém, cobre QUALQUER divergência sob qualquer nome estranho de índice: o refutador provou, com
    # índice temporário mas COMPLETO e um tsv genuinamente defasado, que o veredito muda só pelo NOME
    # do arquivo de índice (HARD com índice real, isento com o temporário). Estreitar ao subconjunto
    # estrito NÃO foi feito nesta leva — por isso a mensagem passou a DECLARAR que não verificou, em
    # vez de afirmar que não há defeito. GATILHO: o próximo sinal de pathspec, ou a próxima leva que
    # tocar esta regra.
    case "${GIT_INDEX_FILE:-}" in
      ""|*/index|*/index.lock) : ;;   # índice REAL do repo → o veredito vale
      *)
        violation "SOFT" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): [kg-read-index/PATHSPEC-NAO-JULGAVEL] commit com pathspec usa índice TEMPORÁRIO (GIT_INDEX_FILE=${GIT_INDEX_FILE}), e o gerador enumera o corpus por \`git ls-files\` — um \`.kg.yaml\` novo fora do pathspec desaparece e o índice PODE parecer defasado sem estar. ESTA GUARDA NÃO VERIFICOU se há defeito — ela declara que NÃO PODE JULGAR aqui, e isso NÃO é \"sem divergência\". NÃO regenere sob este índice (encurtaria o índice bom): faça um commit ÚNICO, sem pathspec, que é onde o veredito vale."
        return ;;
    esac
    # A CURA VEM PRIMEIRO (SAC-1049, sinal do hub de 2026-12-09): a mensagem já citava o comando, mas no fim, depois
    # do diagnóstico, e sem dizer que a defasagem não é defeito da mudança de quem commita. O índice defasado chega
    # por merge (gêmeo, develop) sem nenhum `.kg.yaml` staged, então o auto-fix do pre-commit não dispara, e o time
    # do hub fugiu pelo --no-verify. Agora a recusa abre pela cura copiável, com o `git add`.
    if [ "${_diverge}" -eq 1 ]; then
      # no postmerge o PR não estagia projeção (REGRA 124) e o escritor pós-merge não esvazia o índice (sai rc 3)
      local _r84_empty=' da raiz do repo e estagie: : > docs/onion/kg-read-index.tsv && git add docs/onion/kg-read-index.tsv'
      [ "${PROJECTION_MODE:-}" = postmerge ] && _r84_empty=': aqui é ato de quem opera a main, não deste PR (neste regime o PR não regenera projeção, a REGRA 124 barra, e o escritor pós-merge não esvazia o índice)'
      violation "$(_drift_sev)" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): $(_drift_tag)índice DEFASADO vs os \`trace:\` do corpus: o gerador NÃO achou trace de arquivo nenhum e o índice commitado tem linhas. Os \`trace:\` sumiram ou um grafo ficou ilegível (a REGRA 55 diz qual). Regenerar NÃO cura aqui: o gerador sai rc 3 e deixa o índice intacto. Conserte o grafo; se os traces saíram de propósito, esvazie à mão${_r84_empty}"
    elif [ "${PROJECTION_MODE:-}" = postmerge ]; then
      violation "$(_drift_sev)" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): $(_drift_tag)índice DEFASADO vs os \`trace:\` do corpus; não o regenere neste PR."
    else
      violation "$(_drift_sev)" "docs/onion/kg-read-index.tsv" "REGRA 84 (Índice de leitura do KG em sincronia com os traces): $(_drift_tag)índice DEFASADO vs os \`trace:\` do corpus. CURA: o índice é projeção GERADA e quase sempre a defasagem não vem da sua mudança (chega por merge ou por outra branch; se a mudança criou, apagou ou renomeou um alvo de \`trace:\`, vem dela, e a cura é a mesma). Não use --no-verify: regenere da raiz do repo e estagie: ${_r84_cmd} ${_r84_atomic}. Sem isso o hook de leitura fica cego para os nós que faltam."
    fi
  fi
}


# ===========================================================================
# REGRA 85 — Porta pública espelha o core, com catraca [SOFT]
# previne: a porta MENTIR sobre o que o core é, por falta de re-materialização
# aplica-se: source
#   O `materialize-door.sh` resolve o COMO se publica. O QUANDO era uma frase —
#   "toda leva mergeada em main que toque a superfície que viaja" — e frase não
#   dispara. Medido 2026-09-17: `onion-standalone` estava 377 commits atrás na
#   superfície que viaja, parado desde 2026-07-19. Não é negligência de ninguém:
#   é o modo de falha previsível de um gatilho que depende de alguém lembrar.
#   E o custo é específico: porta defasada não fica "desatualizada", ela MENTE
#   sobre o core para quem a usa como referência.
#   CATRACA, nunca muro: reprovar toda porta defasada nasceria vermelho (377) e
#   seria desligada na primeira sexta-feira. O passivo entra no baseline e SÓ
#   ENCOLHE; porta que ANDA PARA TRÁS é HARD. Porta nova nasce com teto BAIXO,
#   porque não tem passivo a carregar.
#   Conta só commit que tocou as raízes de `--emit-scrub-roots`: commit de
#   biografia não defasa a porta — ela não o receberia de qualquer forma.
# ===========================================================================

check_door_staleness() {
  _na_for_role && return 0
  local sc="${SCRIPT_DIR}/door-staleness-check.sh"
  [ -f "${sc}" ] || return 0
  local out rc=0
  out="$(bash "${sc}" "${REPO_ROOT}" 2>&1)" || rc=$?
  [ "${rc}" -eq 0 ] && return 0
  local line
  while IFS= read -r line; do
    case "${line}" in
      # ⚠️ ANDOU-PARA-TRAS DEIXOU DE SER HARD EM 2026-09-24, POR DECISÃO DO MAESTRO, e a razão está
      # medida no próprio `door-staleness-baseline.txt`: a cura que esta linha cobra — re-materializar
      # a porta — SÓ EXISTE DEPOIS DO MERGE, porque materializar do HEAD da branch publicaria trabalho
      # não-mergeado num repo PÚBLICO. Resultado, repetido 5+ vezes no registro deste arquivo: todo PR
      # nascia com HARD que NENHUMA ação dentro dele podia limpar, e `lint-onion-artifacts` não é
      # dispensável no `pr-merge-verified.sh` — por desenho. Uma leva chegou a pagar DUAS
      # materializações (a 18a publicou lint defeituoso só para destravar o merge; a 19a levou a cura).
      # A frase que fecha o argumento já estava escrita DENTRO do `door-staleness-check.sh`: "uma guarda
      # que só pode ser satisfeita depois do merge não é gate de pré-merge". Faltava tirar a conclusão
      # sobre o MOMENTO da cobrança, e é o que a decisão fez (nó D_ONDE_COBRAR_A_DEFASAGEM_DA_PORTA).
      # A cobrança mudou de LUGAR, não desapareceu: `onion-door-staleness.yml` roda no push para main
      # — o único instante em que re-materializar é possível — e falha lá, alto, com a porta nomeada.
      # SEM-BASELINE e PIN-DESCONHECIDO seguem HARD: não são questão de momento, são registro quebrado.
      *ANDOU-PARA-TRAS*)
        violation "SOFT" "docs/evolution/federation/members.yaml" "REGRA 85 (Porta pública espelha o core, com catraca): [porta/DEFASADA-COBRADA-POS-MERGE] ${line} — medida pelo CACHE do registro; a defasagem real, lida do remoto: bash ops/publish-door.sh --status. A cura é /meta:publish <porta>, sob demanda. NÃO bloqueia este PR nem a main: o workflow \`onion-door-staleness\` é relatório desde a F3 das portas."
        ;;
      # ⚠️ INFORMATIVA POR INTEIRO DESDE A F3 DAS PORTAS (2026-10-10, SAC-92, D_MATRIZ_DE_PORTAS_2026_10:
      # "publicar é sob demanda e nunca trava o desenvolvimento"). SEM-BASELINE e PIN-DESCONHECIDO eram
      # HARD por serem "registro quebrado, não questão de momento" — e o argumento valia enquanto o pin do
      # registro era a verdade sobre a porta. Com o /meta:publish (core-only) o selo é o CARIMBO da porta, lido do
      # remoto (`ops/publish-door.sh --status`), e o `onion_version` do members.yaml virou CACHE: ninguém
      # mais o avança por PR. Cobrar HARD sobre um cache faria todo PR comum depender de manter um campo
      # que não é mais a fonte — o deadlock que a matriz decidiu desfazer. O sinal FICA, rotulado.
      *SEM-BASELINE*|*PIN-DESCONHECIDO*)
        violation "SOFT" "docs/evolution/federation/members.yaml" "REGRA 85 (Porta pública espelha o core, com catraca): [registro/CACHE-QUEBRADO] ${line} — o pin do registro é cache desde a F3; o fato é o carimbo publicado: bash ops/publish-door.sh --status. Informativo, não bloqueia."
        ;;
      ERRO*) violation "SOFT" ".claude/validation/door-staleness-check.sh" "REGRA 85 (Porta pública espelha o core, com catraca): [porta/NAO-MEDIDO] a guarda não pôde julgar — ${line}. Isto NÃO é 'portas em dia'; a medida que vale é bash ops/publish-door.sh --status." ;;
    esac
  done <<< "${out}"
}

# ===========================================================================
# REGRA 93 — KB de terceiro declara a QUE VERSÃO se aplica [HARD + SOFT]
# previne: documentação que caduca sem dizer para qual versão ela valia
#   Reforço do maestro em 2026-09-30, com campo e escopo selados por ele:
#   "documentações devem seguir versões". A casa tinha `verified_at` — QUANDO
#   alguém olhou — e nada que dissesse A QUE o documento se aplica. As duas
#   dimensões são independentes: data sem versão não responde "isto vale para a
#   MINHA instalação?", que é a pergunta de quem abre uma KB de plataforma.
#   Medido no dia: ZERO das 10 KBs de tools/+platforms declarava a versão do
#   que documentava, e o par bi-temporal (`valid_from` × `verified_at`) já
#   existia no corpus de pesquisa com 132 usos, sem nunca chegar às KBs.
#   NÃO reusa `version:` porque esse campo JÁ significa duas coisas: na maioria
#   é a versão da própria KB, mas a KB do Runflow usava-o para a versão do ALVO.
#   COBRA AS DUAS COISAS — bloco `---` presente E o campo dentro dele — porque
#   uma passada adversarial provou que carimbo escrito sem o bloco é PROSA: o
#   extrator do gate devolve vazio e o carimbo fica invisível. Exigir só o campo
#   seria fail-open.
#   ESCOPO `tools/` + `platforms/`: as pastas cujo propósito é documentar
#   artefato de terceiro. O escopo por FORMA foi medido e rejeitado — 55 de 109
#   KBs citam versão no corpo, a maioria de passagem.
#   CATRACA: isenção legítima (KB de padrão DA CASA) vai ao baseline com razão
#   escrita; o baseline só encolhe; KB nova sem o campo é HARD.
# ===========================================================================
check_kb_applies_to() {
  local sc="${SCRIPT_DIR}/kb-applies-to-check.sh"
  [ -f "${sc}" ] || return 0
  local out rc=0
  out="$(bash "${sc}" "${REPO_ROOT}" 2>/dev/null)" || rc=$?
  if [ "${rc}" -eq 3 ]; then
    violation "SOFT" ".claude/validation/kb-applies-to-check.sh" "REGRA 93 (KB de terceiro declara a QUE VERSÃO se aplica): a guarda não pôde julgar (rc=3) — docs/knowledge-base ausente. Recusa não é aprovação."
    return 0
  fi
  local line
  while IFS= read -r line; do
    case "${line}" in
      *PASSIVO*)
        violation "SOFT" ".claude/validation/kb-applies-to-baseline.txt" "REGRA 93 (KB de terceiro declara a QUE VERSÃO se aplica): ${line}"
        ;;
      *SEM-FRONTMATTER*|*SEM-CAMPO*)
        violation "HARD" "docs/knowledge-base" "REGRA 93 (KB de terceiro declara a QUE VERSÃO se aplica): ${line}"
        ;;
    esac
  done <<< "${out}"
}

# ===========================================================================
# REGRA 94 — MUTANTE esquecido na árvore [HARD]
# previne: teste de mutação que morre no meio e deixa o repo PIOR que antes
#   DANO CONSUMADO em 2026-10-01: um `exit 137` (SIGKILL do OOM killer) matou a sessão no meio
#   de um teste de mutação e deixou um `git add` plantado dentro do `.githooks/pre-commit` — que
#   era PRECISAMENTE o defeito que a guarda recém-escrita existia para pegar. A restauração era
#   um `cp` DEPOIS do laço, e `cp` depois do laço só roda se o processo sobreviver.
#   ⚠️ E `trap` NÃO RESOLVE: trap não intercepta SIGKILL. Um helper que confie só nele é cura
#   falsa para o caso que de fato ocorreu. Por isso a defesa é em DUAS camadas, e esta é a que
#   NÃO depende do processo sobreviver: todo mutante plantado por `ops/mutate-and-restore.sh`
#   carrega um marcador (o helper RECUSA plantar sem ele), e o marcador na árvore significa uma
#   coisa só — alguém mutou e não restaurou.
#   SEM CATRACA e SEM BASELINE, de propósito: mutante esquecido não é passivo a tolerar com o
#   tempo, é contaminação a remover agora. É a única classe desta casa que nasce HARD puro.
# ===========================================================================
check_mutant_leftover() {
  local sut="${SCRIPT_DIR}/mutant-leftover-check.sh"
  [ -x "${sut}" ] || return 0
  local out rc=0
  out="$(bash "${sut}" "${REPO_ROOT}" 2>&1)" || rc=$?
  if [ "${rc}" = "3" ]; then
    violation "SOFT" ".claude/validation/mutant-leftover-check.sh" "REGRA 94 (MUTANTE esquecido na árvore): a guarda não pôde julgar (rc=3) — sem git ou alvo ilegível. Recusa NÃO é aprovação: ${out}"
    return 0
  fi
  [ -n "${out}" ] || return 0
  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    violation "HARD" "${line#REGRA 94: }" "REGRA 94 (MUTANTE esquecido na árvore): ${line#REGRA 94: }"
  done <<< "${out}"
}


# ===========================================================================
# REGRA 95 — Anúncio que afirma ZERO sobre classe verificável sem medição [HARD + SOFT]
# previne: o ÚNICO documento que chega ANTES do merge desligar a ação do adotante com um zero em prosa
#   DANO CONSUMADO (2026-08-31, re-medido em 2026-09-16): um anúncio do core escreveu "As portas
#   estão OK (nenhuma sem prefixo de bind)" enquanto a catraca da MESMA leva contava 38 exposições,
#   o relatório dentro da branch dizia o número certo, e o PRÓPRIO anúncio citava "os 38 casos
#   legados" doze linhas antes. Quem leu só o anúncio concluiu que não havia o que fazer, e a
#   dívida tolerada ficou tolerada PARA SEMPRE porque ninguém foi avisado.
#   POR QUE SÓ O ZERO: o mesmo anúncio errou um não-zero ("3 fallbacks" onde o padrão produzia 19
#   em 10 variáveis) — e ISSO é indetectável por grep, que não sabe a contagem verdadeira. A
#   assimetria que sobra é a que paga: um não-zero errado ainda PROVOCA ação; um zero desliga a
#   ação inteira. A guarda cobra o zero e DECLARA que não cobre o resto.
#   ESCOPO PROSPECTIVO: só anúncios de 1º nível em outbox/<id>/ — onde a cura ainda existe.
#   `_processed/` já viajou e história não se reescreve. Medido 2026-10-01: 0 em 1º nível, logo
#   nasce SEM-OBJETO (que é DECLARAÇÃO, não conformidade) e morde o próximo anúncio.
#   A UNIDADE É A FRASE: a 1ª versão casava linha a linha e NÃO pegou o próprio dano que a
#   motivou, porque o wrap do markdown parte a afirmação em duas linhas. Toda a lógica vive em
#   announce-zero-claim-check.sh + .py.
# ===========================================================================
check_announce_zero_claim() {
  local sut="${SCRIPT_DIR}/announce-zero-claim-check.sh"
  [ -x "${sut}" ] || return 0
  # CORE-ONLY: o outbox da federação é deste repo; exigi-lo do adotante o faria nascer vermelho
  # num diretório que não é dele (mesma razão das REGRAS 80/81).
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  local out rc=0
  out="$(bash "${sut}" "${REPO_ROOT}" 2>&1)" || rc=$?
  if [ "${rc}" = "3" ]; then
    violation "SOFT" ".claude/validation/announce-zero-claim-check.sh" "REGRA 95 (Anúncio que afirma ZERO sobre classe verificável sem medição): a guarda não pôde julgar (rc=3) — sem git ou sem python3. Recusa NÃO é aprovação: ${out}"
    return 0
  fi
  [ -n "${out}" ] || return 0
  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    case "${line}" in
      *'[anuncio-zero/SEM-OBJETO]'*)
        violation "SOFT" "docs/evolution/federation/outbox" "REGRA 95 (Anúncio que afirma ZERO sobre classe verificável sem medição): ${line#REGRA 95: }"
        ;;
      *)
        violation "HARD" "${line#REGRA 95: }" "REGRA 95 (Anúncio que afirma ZERO sobre classe verificável sem medição): ${line#REGRA 95: }"
        ;;
    esac
  done <<< "${out}"
}

# ===========================================================================
# REGRA 92 — Papel da porta no registro concorda com o CARIMBO dela [HARD + SOFT]
# previne: o materializador ler o papel ERRADO e cortar maquinaria da porta pública
# aplica-se: source
#   Duas fontes para o mesmo fato — `role:` no `members.yaml` (anotado à mão) e
#   `role:` no `.claude/.onion-version` do clone (carimbado pela materialização) —
#   e nada cobrava que concordassem. Medido em 2026-09-30: o registro dizia
#   `standalone` para a `onion-core` enquanto o CARIMBO dela dizia `hub`. (A 1ª versão desta nota
#   dizia "as ONZE materializações anteriores carimbaram hub" — número DECLARADO, não verificável:
#   o `door-staleness-baseline.txt` guarda pins, não o `--role` de cada rodada. Corrigido por
#   passada adversarial: o que sustenta a escolha de `hub` é o carimbo vivo + a doutrina, não a
#   contagem.) Eu li o REGISTRO, materializei com `--role standalone`, e a
#   face PÚBLICA do core perdeu 85 arquivos de meta-fábrica — contra o que o
#   CLAUDE.md declara dela ("mesma plataforma, mesma maquinaria, sem biografia").
#   O predicado é PARIDADE, e isso é deliberado: embutir aqui a tabela "que papel
#   cada porta deve ter" criaria uma TERCEIRA fonte, que caduca junto. Quem decide
#   QUAL é o certo é a doutrina (public-door-vs-private-core.md) — a guarda só
#   impede que as duas fontes contem histórias diferentes.
#   Fronteira DECLARADA: julga só o que pode LER. Sem o clone (o caso do CI) ela
#   declara NÃO-MEDIDO, nunca passa em silêncio.
# ===========================================================================
check_door_role_parity() {
  _na_for_role && return 0
  local sc="${SCRIPT_DIR}/door-role-parity-check.sh"
  [ -f "${sc}" ] || return 0
  local out rc=0
  # 2>&1 NÃO é descuido: a DECLARAÇÃO de não-medido sai no stderr, e descartá-la aqui tornaria a
  # guarda MUDA exatamente no ambiente onde ela não mede (o CI não tem os clones das portas) — o
  # fail-open silencioso que o próprio SUT existe para evitar. Ele sai 0 nesse caso, então sem
  # capturar o stderr o lint voltaria "sem violação" de um lugar onde nada foi medido.
  out="$(bash "${sc}" "${REPO_ROOT}" 2>&1)" || rc=$?
  # rc=3 é RECUSA de julgar (sem registro, sem python3) — e recusa NÃO é aprovação.
  if [ "${rc}" -eq 3 ]; then
    violation "SOFT" ".claude/validation/door-role-parity-check.sh" "REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela): a guarda não pôde julgar (rc=3) — sem members.yaml legível ou sem python3, a paridade não foi medida. Não é 'sem divergência'."
    return 0
  fi
  # rc=0 pode significar DUAS coisas — "medi e concordam" ou "não pude medir" — e a diferença tem de
  # aparecer. Quando há porta não-medida, o lint diz isso em voz alta (SOFT), como a REGRA 82 já faz
  # com "paridade NÃO MEDIDA aqui": informa sem bloquear, porque o CI não tem clone e não deveria.
  if grep -q 'NÃO MEDIDA' <<< "${out}"; then
    violation "SOFT" ".claude/validation/door-role-parity-check.sh" "REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela): [porta/PARIDADE-NAO-MEDIDA] $(grep -m1 'NÃO MEDIDA' <<< "${out}") A cobrança acontece onde os clones existem (máquina do maestro); aqui a guarda declara que não sabe, em vez de passar em silêncio."
  fi
  [ "${rc}" -eq 0 ] && return 0
  local line
  while IFS= read -r line; do
    case "${line}" in
      # ADOTANTE (desde 2026-10-07): compatibilidade registro×carimbo por mapa, SOFT — a cura pode morar
      # no clone dele (carimbo, ato da sessão dele, I3) e nenhuma edição neste PR a garante. Vem ANTES
      # dos padrões de porta porque `*CARIMBO-AUSENTE*` também casaria a tag do adotante.
      *"[adotante/"*)
        violation "SOFT" "docs/evolution/federation/members.yaml" "REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela): ${line}"
        ;;
      # ⚠️ POR QUE ISTO É HARD, quando a REGRA 85 vizinha teve de virar SOFT: lá a cura é
      # RE-MATERIALIZAR a porta, o que só é possível DEPOIS do merge (materializar do HEAD da branch
      # publicaria trabalho não-mergeado num repo público) — HARD que nenhuma ação dentro do PR limpa.
      # Aqui a cura cabe no PR: o carimbo diz o que a porta É (behavior-over-declaration), e alinhar o
      # `members.yaml` a ele é uma edição neste repo — foi exatamente a cura de 2026-09-30 (7758a85a).
      # O cenário que NÃO cabe no PR é a troca INTENCIONAL de papel, e a passada adversarial estava
      # certa em cobrar o caminho: editar o registro deixaria HARD até re-materializar, e materializar
      # do HEAD de uma branch publicaria trabalho não-mergeado (o que a decisão de 2026-09-24 proíbe).
      # A saída NÃO é `--no-verify`: a troca deliberada se faz em DUAS levas — (1) depois do merge,
      # `ops/materialize-door.sh <clone> --role <novo> --force-role-change` move o carimbo; (2) o PR
      # seguinte alinha o `role:` do registro, e aí a paridade fecha verde. A ordem é essa porque o
      # carimbo é o que a porta É; o registro o segue.
      *PAPEL-DIVERGE*)
        violation "HARD" "docs/evolution/federation/members.yaml" "REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela): ${line}"
        ;;
      # Registro quebrado, não questão de momento — mesma classe do SEM-BASELINE da 85.
      *SEM-ROLE*)
        violation "HARD" "docs/evolution/federation/members.yaml" "REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela): ${line}"
        ;;
      # O carimbo vive no CLONE, fora deste repo: a cura é re-materializar, logo pós-merge ⇒ SOFT.
      *CARIMBO-AUSENTE*|*CARIMBO-INCOMPLETO*)
        violation "SOFT" "docs/evolution/federation/members.yaml" "REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela): ${line} — re-materialize a porta (bash ops/materialize-door.sh <clone>) para o carimbo voltar a declarar o papel. SOFT porque a cura mora no clone, não neste PR."
        ;;
    esac
  done <<< "${out}"
}


# ===========================================================================
# REGRA 86 — Workflow de CI PARSEIA como YAML [HARD]
# previne: workflow inexecutável passando por existente, e guarda morta por sintaxe
#   Medido 2026-09-17: `onion-review-diagnose.yml` tinha DOIS blocos `env:` no mesmo
#   job e o YAML inteiro não parseava. Ele ficou INEXECUTÁVEL — e com ele a instrução
#   que o `onion-review.yml` dá em prosa: *"não reescreva causa neste bloco sem rodar
#   o diagnóstico"*. A doutrina mandava não adivinhar e apontava para um instrumento
#   morto; adivinhar virava a única coisa que sobrava.
#   POR QUE NADA PEGOU, e é a forma do defeito: o `workflow_dispatch` só falha quando
#   alguém DISPARA, e o gatilho `pull_request` do arquivo é restrito a ele mesmo —
#   ninguém mais o tocou desde que quebrou (um dia inteiro). O harness CONTAVA os
#   workflows (`harness-inventory.sh`) e nunca os LIA: contar não é validar, e SSOT
#   que conta artefato quebrado conta um número que parece saúde.
#   Guarda que só se exercita quando invocada à mão envelhece calada.
# ===========================================================================
# REGRA 88 — Job de workflow que EXECUTA arquivo do repo faz checkout [HARD]
# previne: job sem `actions/checkout` invocando script versionado; o bash sai 127 e o `rc != 0`
#          vira reprovacao de TODO PR, com mensagem que acusa o codigo revisado em vez do gate.
#
# POR QUE EXISTE (medido 2026-09-20, achado por passada adversarial, NAO por leitura): o job
# `onion-review-verdict` viveu meses sem arvore — e com razao, so lia `needs.*.outputs`. Ao mover
# a decisao do gate para um script do repo, introduzi a PRIMEIRA dependencia de arquivo naquele
# job e nao percebi. Sem checkout: `bash .claude/validation/review-verdict.sh` -> 127 -> exit 1 em
# TODO PR revisado, inclusive os `conforme` (44 dos ultimos 56), com a mensagem FALSA "apontou 0
# violação(ões)". E o PR que introduzia o defeito NAO podia mede-lo: editar `onion-review.yml`
# faz a action se auto-pular, entao o caminho so acenderia no PR SEGUINTE, ja em main.
#
# TETO DECLARADO: olha `run:` de steps do MESMO job e procura invocacao de caminho versionado por
# prefixo conhecido. Nao resolve variavel (`${{ env.X }}/s.sh`), nao segue `uses:` de action
# composta, e nao sabe de `working-directory`. Cobre a forma que produziu o incidente; o que nao
# alcanca, nao finge alcancar.
check_workflow_job_needs_checkout() {
  command -v python3 >/dev/null 2>&1 || return 0   # sem parser nao se opina (skip gracioso)
  local out
  out="$(python3 - "${REPO_ROOT}" <<'PYCK'
import sys, os, glob, yaml
root = sys.argv[1]
PREF = ('.claude/', 'ops/', '.githooks/', 'scripts/', './.claude/', './ops/')
bad = []
for wf in sorted(glob.glob(os.path.join(root, '.github', 'workflows', '*.yml'))
                 + glob.glob(os.path.join(root, '.github', 'workflows', '*.yaml'))):
    try:
        doc = yaml.safe_load(open(wf, encoding='utf-8'))
    except Exception:
        continue                      # YAML quebrado e assunto de check_workflows_parse
    if not isinstance(doc, dict):
        continue
    for jname, job in (doc.get('jobs') or {}).items():
        if not isinstance(job, dict):
            continue
        steps = job.get('steps') or []
        if not isinstance(steps, list):
            continue
        tem_checkout = any(
            isinstance(st, dict) and str(st.get('uses') or '').startswith('actions/checkout')
            for st in steps)
        if tem_checkout:
            continue
        for st in steps:
            if not isinstance(st, dict):
                continue
            run = st.get('run')
            if not isinstance(run, str):
                continue
            for linha in run.splitlines():
                t = linha.strip()
                for tok in t.split():
                    if tok.startswith(PREF) and (tok.endswith('.sh') or tok.endswith('.py')):
                        bad.append((os.path.relpath(wf, root), jname, tok))
                        break
                else:
                    continue
                break
for w, j, tok in bad:
    print('%s\t%s\t%s' % (w, j, tok))
PYCK
)" || return 0
  [ -n "${out}" ] || return 0
  # ⚠️ CATRACA, NAO HARD NU — e a razao esta escrita no cabecalho da guarda de idioma desta casa:
  #    "dividas existente e SOFT e ocorrencia NOVA e HARD; nascer HARD sobre divida velha e como se
  #    ensina a desligar um gate". Esta regra VIAJA no `lint-artifacts.sh`, entao todo adotante a
  #    recebe — e um adotante com 3 jobs nessa forma teria 3 HARD no dia 1, sobre workflows que o
  #    Onion nao escreveu. Baseline vazio AQUI (0 violacoes medidas); o adotante gera o dele com
  #    `--emit-baseline`. Mesmo padrao da REGRA 45 e da REGRA 49.
  local _r88_base="${SCRIPT_DIR}/workflow-checkout-baseline.txt" _r88_tol=0
  local wf job tok _r88_key _r88_sev
  while IFS=$'\t' read -r wf job tok; do
    [ -n "${wf}" ] || continue
    _r88_key="${wf}	${job}"
    if [ -f "${_r88_base}" ] && LC_ALL=C grep -qxF "${_r88_key}" "${_r88_base}"; then
      _r88_tol=$((_r88_tol+1)); continue
    fi
    violation "HARD" "${wf}" "REGRA 88 (Job de workflow que EXECUTA arquivo do repo faz checkout): job \`${job}\` roda \`${tok}\` e NAO tem step \`actions/checkout\` — sem arvore o bash sai 127 e o job reprova TODO PR, culpando o codigo revisado em vez do proprio gate"
  done <<< "${out}"
  [ "${_r88_tol}" -gt 0 ] && violation "SOFT" "${_r88_base#"${REPO_ROOT}/"}" "REGRA 88 (Job de workflow que EXECUTA arquivo do repo faz checkout): [workflow-checkout/PASSIVO] ${_r88_tol} job(s) tolerado(s) pelo baseline — a metrica de saude e este numero DIMINUINDO"
  return 0
}

check_workflows_parse() {
  command -v python3 >/dev/null 2>&1 || return 0   # sem parser não se opina (skip gracioso)
  local wf
  while IFS= read -r wf; do
    [ -n "${wf}" ] || continue
    [ -f "${REPO_ROOT}/${wf}" ] || continue
    # ⚠️ `yaml.safe_load` SOZINHO NÃO BASTA, e a bancada me pegou nisto na primeira redação desta
    # guarda: o YAML padrão ACEITA chave duplicada (fica com a última), enquanto o parser do
    # GitHub a REJEITA. Ou seja, a versão ingênua desta regra passaria verde no defeito EXATO que
    # a originou (`env:` duplicado) — meia-cura, que nesta casa é cura nenhuma. O loader abaixo
    # levanta na duplicata, que é o contrato do consumidor real.
    local err
    err="$(python3 - "${REPO_ROOT}/${wf}" 2>&1 <<'PYWF'
import sys, yaml
class Estrito(yaml.SafeLoader): pass
def _sem_duplicata(loader, node, deep=False):
    vistas = set()
    for k, _ in node.value:
        chave = loader.construct_object(k, deep=deep)
        if chave in vistas:
            raise yaml.constructor.ConstructorError(
                None, None, "chave duplicada: '%s' (o GitHub rejeita; o YAML padrao aceita e fica com a ultima)" % (chave,), k.start_mark)
        vistas.add(chave)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)
Estrito.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _sem_duplicata)
with open(sys.argv[1], encoding='utf-8') as fh:
    yaml.load(fh, Loader=Estrito)
PYWF
)" && continue
    violation "HARD" "${wf}" "REGRA 86 (Workflow de CI PARSEIA como YAML): o arquivo NÃO parseia — o GitHub recusa o workflow inteiro e ele fica inexecutável, mas segue no repo parecendo vivo ($(printf '%s' "${err}" | tr '\n' ' ' | cut -c1-160))"
  done < <(git -C "${REPO_ROOT}" ls-files '.github/workflows/*.yml' '.github/workflows/*.yaml' 2>/dev/null)
}

# ===========================================================================
# REGRA 16 — Contagem de inventário-TOTAL divergente da SSOT [SOFT]
# previne: contagem-TOTAL do inventário divergindo da SSOT
#   Checa SÓ frases-de-total CANÔNICAS contra inventory.sh — nunca 'N comandos' cru
#   nem 'N especializados' (palavra comum em por-categoria/feature). Marcadores de
#   total confiáveis: 'N comandos invocáveis', 'N comandos em M categorias',
#   'N agentes ...em M categorias' (qualquer texto antes de 'em N categorias') e
#   'N Knowledge Bases'. FORMATOS AMPLIADOS (2026-06): parentético '(N total)'
#   ANCORADO no substantivo da linha (agentes/comandos); aproximado 'N+ comandos|agentes'
#   com GUARDA ANTI-ORQUESTRAÇÃO (pula ranges 'A-B+' e linhas paralel/frota/fan-out — 'N+ agentes'
#   ali é carga de runtime, não inventário); composto 'N comandos, M agentes, P skills,
#   K knowledge bases' (ordem inversa da combinada → não colidem). Assim NÃO flaga métricas de frota
#   ('28 agentes' de um run), breakdowns ('4 comandos especializados de docs',
#   '3 agentes especializados criados') nem snapshots. Complementa a Regra 9 (só CLAUDE.md).
#   FORMATOS 2026-08 (achado PR #517 — 'N skills' driftou em docs/INDEX.md e na KB de
#   identidade SEM nenhum feeder disparar; causa: forma de frase, não ausência de guarda):
#   bare 'N skills' ANCORADO ('.claude/skills/' ou 'skills de orquestração' na MESMA
#   linha — sem âncora, 'skills' é ruído de prosa comum demais para o SOFT confiar);
#   forma INVERTIDA rótulo→número em TABELA ('| Skills | 5 |', '| Comandos invocáveis |
#   99 |' — os 4 rótulos canônicos, valor = 1º inteiro da célula); parentética invertida
#   'Knowledge Bases (N documentos...)' (âncora 'documentos' — não 'arquivos', que tem
#   semântica DIFERENTE em sítios reais, ex. '(N arquivos, incl. index)').
#   SOFT: heurística sobre linguagem natural — surfaca drift sem bloquear CI por FP.
#   ISENTA: docs/analysis/ (datado), .claude/sessions/ (gitignored), docs/materials/
#   (derivado — deferido), docs/onion/inventory.md (SSOT), e frontmatter
#   status:snapshot / type:adr / type:evolution-backlog.
# ===========================================================================
# Devolve o arquivo com a TABELA DE CUSTO em branco (linhas vazias no lugar, a estrutura fica). É dela que os dois
# feeders de TABELA da REGRA 16 (Contagem de inventário-TOTAL divergente da SSOT) leem; os de prosa leem o arquivo
# inteiro. Por que existe (SAC-1303, 2026-12-15): «Agentes» na tabela de custo de uma pesquisa é o número de
# subagentes do run. Dois sítios reais, duas formas: grandezas no CABEÇALHO (`| Run | Agentes | Tokens | Duração |`)
# e grandezas na 1ª COLUNA (`| Tokens | … |`, `| Agentes | 27 |`, `| Duração | … |`).
# Tabela de custo = 2+ grandezas DISTINTAS entre tokens, duração, custo e run, E nenhuma menção a comandos, skills ou
# KBs no cabeçalho, na 1ª coluna ou na linha Total (em qualquer posição da célula, como o is_pop do feeder de Total).
# As duas metades seguram: com uma grandeza só, uma tabela de inventário com coluna «Tokens» ficaria cega; sem o
# veto, a tabela mista da KB onion-framework-identity.md (inventário + custo do /meta:evolve) ficaria cega.
# LIMITE DECLARADO: inventário que rotula SÓ agentes e traz 2+ grandezas de custo sai da varredura: na forma, é igual ao
# custo de um run. Busca no corpus em 2026-12-15 (23 tabelas apagadas): nenhum caso real.
# Não isenta arquivo por `run_id:`: a prosa do mesmo arquivo segue julgada. awk POSIX, casa em LC_ALL=C.
# Os comentários «header cells» e «row labels» são âncora dos mutantes da bancada (run_r16_table_total_selftests).
_r16_without_cost_tables() {
  awk '
    function classify(t) {
      gsub(/[*`_]/, "", t); sub(/^[ \t]+/, "", t); t = tolower(t)
      if (t ~ /^tokens?([^a-z]|$)/) dim["tokens"] = 1
      if (t ~ /^(dura(ç|c)(ã|a)o|duration|tempo|min(utos?)?)([^a-z]|$)/) dim["duration"] = 1
      if (t ~ /^((custos?|costs?)([^a-z]|$)|us\$)/) dim["cost"] = 1
      if (t ~ /^runs?([^a-z]|$)/) dim["run"] = 1
      veto(t)
    }
    function veto(t) { if (tolower(t) ~ /comandos|skills|knowledge[ \t]+bases|kbs/) inventory = 1 }
    function flush_table(   i, k, nd, nc, c) {
      if (!n) return
      split("", dim); inventory = 0; nd = 0
      nc = split(row[1], c, "|")
      for (i = 2; i < nc; i++) classify(c[i])                       # header cells
      for (i = 2; i <= n; i++) { split(row[i], c, "|"); classify(c[2]) }  # row labels
      for (i = 2; i <= n; i++) if (row[i] ~ /^\|[ \t]*(\*\*)?Total(\*\*)?[ \t]*\|/) veto(row[i])  # total row cells
      for (k in dim) nd++
      for (i = 1; i <= n; i++) print ((nd >= 2 && !inventory) ? "" : row[i])
      n = 0
    }
    /^\|/ { row[++n] = $0; next }
    { flush_table(); print }
    END { flush_table() }
  ' "$1"
}

check_inventory_total_drift() {
  local env_out cmd agent cats agent_cats kb skill n pair num ct line cn an sn kn lbl tables
  env_out="$(bash "${SCRIPT_DIR}/inventory.sh" --env 2>/dev/null || true)"
  # Sem env (inventário ausente/vazio num adotante mínimo ou recém-adotado, antes de gerar o
  # inventário) → nada a comparar; a ausência é da REGRA 8, não desta. Sem este guard, os 'grep'
  # abaixo não casam → exit 1 → sob 'set -euo pipefail' abortavam o LINT INTEIRO (mesma classe da
  # REGRA 36; achado 2026-07-22 ao testar a REGRA 40 num sandbox de adotante). [[fix-must-become-mechanism]]
  [ -n "${env_out}" ] || return 0
  cmd="$(printf '%s\n' "${env_out}" | grep '^ONION_COMMANDS_TOTAL=' | cut -d= -f2)"
  agent="$(printf '%s\n' "${env_out}" | grep '^ONION_AGENTS_TOTAL=' | cut -d= -f2)"
  cats="$(printf '%s\n' "${env_out}" | grep '^ONION_COMMAND_CATEGORIES=' | cut -d= -f2)"
  # Categorias de AGENTE ≠ categorias de COMANDO (podem divergir: ex. 10 cmd-cats × 9 agent-cats).
  # Usar a var própria evita validar/afirmar 'N agentes em <cmd_cats> categorias' (falso).
  agent_cats="$(printf '%s\n' "${env_out}" | grep '^ONION_AGENT_CATEGORIES=' | cut -d= -f2)"
  kb="$(printf '%s\n' "${env_out}" | grep '^ONION_KBS_TOTAL=' | cut -d= -f2)"
  skill="$(printf '%s\n' "${env_out}" | grep '^ONION_SKILLS_TOTAL=' | cut -d= -f2)"
  [ -n "${cmd}" ] || return 0

  while IFS= read -r -d '' f; do
    inventory_scope_excluded "${f}" && continue
    tables="$(_r16_without_cost_tables "${f}")"

    # 'N comandos invocáveis' — 'invocáveis' é marcador de TOTAL (nunca por-categoria)
    while IFS= read -r n; do
      if [ -n "${n}" ] && [ "${n}" != "${cmd}" ]; then
        violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT: '${n} comandos invocáveis' (esperado ${cmd}) — derive de inventory.md (/meta:inventory)"
      fi
    done < <(grep -oiE '[0-9]+ comandos invocáveis' "${f}" 2>/dev/null | grep -oE '^[0-9]+')

    # 'N comandos [...] em M categorias' — frase-de-total canônica.
    # COBERTURA AMPLIADA: '[^.,|]*' permite qualificadores entre 'comandos' e 'em'
    # (ex.: '86 comandos especializados organizados em 9 categorias'); '[^.,|]'
    # barra vírgula/ponto/pipe → não atravessa frases nem casa linha de tabela.
    # Subsume a forma estrita 'N comandos em M categorias'.
    while IFS= read -r pair; do
      [ -z "${pair}" ] && continue
      num="$(printf '%s' "${pair}" | grep -oE '^[0-9]+')"
      ct="$(printf '%s' "${pair}" | grep -oE '[0-9]+ categorias' | grep -oE '^[0-9]+')"
      if [ -n "${num}" ] && [ "${num}" != "${cmd}" ]; then
        violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT: '${pair}' (esperado ${cmd} comandos) — /meta:inventory"
      fi
      if [ -n "${ct}" ] && [ "${ct}" != "${cats}" ]; then
        violation "SOFT" "${f}" "contagem de categorias divergente da SSOT: '${pair}' (esperado ${cats}) — /meta:inventory"
      fi
    done < <(grep -oiE '[0-9]+ comandos[^.,|]*em [0-9]+ categorias' "${f}" 2>/dev/null)

    # 'N agentes ... em M categorias' — qualquer texto entre 'agentes' e 'em N categorias'
    # (de IA / especializados / IA distribuídos); o qualificador 'em N categorias' marca o total
    while IFS= read -r pair; do
      [ -z "${pair}" ] && continue
      num="$(printf '%s' "${pair}" | grep -oE '^[0-9]+')"
      ct="$(printf '%s' "${pair}" | grep -oE '[0-9]+ categorias' | grep -oE '^[0-9]+')"
      if [ -n "${num}" ] && [ "${num}" != "${agent}" ]; then
        violation "SOFT" "${f}" "contagem-total de agentes divergente da SSOT: '${pair}' (esperado ${agent}) — /meta:inventory"
      fi
      if [ -n "${ct}" ] && [ "${ct}" != "${agent_cats}" ]; then
        violation "SOFT" "${f}" "contagem de categorias de agentes divergente da SSOT: '${pair}' (esperado ${agent_cats}) — /meta:inventory"
      fi
    done < <(grep -oiE '[0-9]+ agentes[^.,|]*em [0-9]+ categorias' "${f}" 2>/dev/null)

    # 'N agentes e/, M comandos' — frase-de-total COMBINADA (ex.: descrição do
    # agente @onion 'conhecimento completo de 49 agentes e 84 comandos'). Valida
    # ambos os números. GUARDA anti-tabela: linhas iniciadas por '|' são breakdown
    # (ex.: '| 3 agentes, 3 comandos |'), não total → puladas (evita falso-positivo).
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      case "${line}" in [[:space:]]*\|*|\|*) continue ;; esac
      pair="$(printf '%s' "${line}" | grep -oiE '[0-9]+ agentes[[:space:]]*[e,][[:space:]]*[0-9]+ comandos' || true)"
      [ -z "${pair}" ] && continue
      num="$(printf '%s' "${pair}" | grep -oE '^[0-9]+')"
      ct="$(printf '%s' "${pair}" | grep -oE '[0-9]+ comandos' | grep -oE '^[0-9]+')"
      if [ -n "${num}" ] && [ "${num}" != "${agent}" ]; then
        violation "SOFT" "${f}" "contagem-total de agentes divergente da SSOT: '${pair}' (esperado ${agent}) — /meta:inventory"
      fi
      if [ -n "${ct}" ] && [ "${ct}" != "${cmd}" ]; then
        violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT: '${pair}' (esperado ${cmd}) — /meta:inventory"
      fi
    done < <(grep -iE '[0-9]+ agentes[[:space:]]*[e,][[:space:]]*[0-9]+ comandos' "${f}" 2>/dev/null)

    # 'N Knowledge Bases' — frase-de-total (forma curta 'KBs' é ambígua em exemplos → não usada)
    while IFS= read -r n; do
      if [ -n "${n}" ] && [ "${n}" != "${kb}" ]; then
        violation "SOFT" "${f}" "contagem-total de KBs divergente da SSOT: '${n} Knowledge Bases' (esperado ${kb}) — /meta:inventory"
      fi
    done < <(grep -oiE '[0-9]+ knowledge bases' "${f}" 2>/dev/null | grep -oE '^[0-9]+')

    # '(N total)' — forma PARENTÉTICA (ex.: header '### Agentes Disponíveis (49 total)').
    # '(N total)' isolado é AMBÍGUO (cmd? agente?) → ANCORA no substantivo da MESMA linha.
    # Guarda anti-tabela: linhas iniciadas por '|' são breakdown, não total.
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      case "${line}" in [[:space:]]*\|*|\|*) continue ;; esac
      n="$(printf '%s' "${line}" | grep -oiE '\([0-9]+ total' | grep -oE '[0-9]+' | head -1 || true)"
      [ -z "${n}" ] && continue
      if grep -qiE 'agentes' <<< "${line}"; then
        if [ "${n}" != "${agent}" ]; then
          violation "SOFT" "${f}" "contagem-total de agentes divergente da SSOT: '(${n} total)' (esperado ${agent}) — /meta:inventory"
        fi
      elif grep -qiE 'comandos' <<< "${line}"; then
        if [ "${n}" != "${cmd}" ]; then
          violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT: '(${n} total)' (esperado ${cmd}) — /meta:inventory"
        fi
      fi
    done < <(grep -iE '\([0-9]+ total' "${f}" 2>/dev/null)

    # 'N+ comandos|agentes' — forma APROXIMADA (ex.: 'ecossistema de 60+ comandos').
    # GUARDA ANTI-ORQUESTRAÇÃO: pula ranges 'A-B+' (o '[^0-9-]' barra o número precedido de '-')
    # e linhas de métrica de EXECUÇÃO (paralel/frota/fan-out/...), que usam 'N+ agentes'
    # para carga de runtime — NÃO inventário (FP real: agent-orchestration-landscape KB).
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      case "${line}" in [[:space:]]*\|*|\|*) continue ;; esac
      if grep -qiE 'paralel|orquestração de workers|orquestração paralela|orchestrator-worker|frota|fan-out|simultân|supervision' <<< "${line}"; then continue; fi
      n="$(printf '%s' "${line}" | grep -oiE '(^|[^0-9-])[0-9]+\+ comandos' | grep -oE '[0-9]+' | head -1 || true)"
      if [ -n "${n}" ] && [ "${n}" != "${cmd}" ]; then
        violation "SOFT" "${f}" "contagem aproximada de comandos divergente da SSOT: '${n}+ comandos' (esperado ${cmd}+) — /meta:inventory"
      fi
      n="$(printf '%s' "${line}" | grep -oiE '(^|[^0-9-])[0-9]+\+ agentes' | grep -oE '[0-9]+' | head -1 || true)"
      if [ -n "${n}" ] && [ "${n}" != "${agent}" ]; then
        violation "SOFT" "${f}" "contagem aproximada de agentes divergente da SSOT: '${n}+ agentes' (esperado ${agent}+) — /meta:inventory"
      fi
    done < <(grep -iE '[0-9]+\+ (comandos|agentes)' "${f}" 2>/dev/null)

    # 'N comandos, M agentes, P skills, K knowledge bases' — forma COMPOSTA numa linha.
    # Ordem comandos→agentes é INVERSA da combinada 'N agentes e M comandos' (acima) → não colidem.
    # O feeder EXIGE a forma CANÔNICA COMPLETA (até 'knowledge bases'): uma enumeração
    # parcial com reticências (ex.: '(79 comandos, 38 agentes, 4 skills…)' em prosa que
    # DESCREVE o anti-padrão de hardcode) é ilustrativa, não um total — não deve flagar.
    # Guarda anti-tabela. Valida cada campo contra sua SSOT.
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      case "${line}" in [[:space:]]*\|*|\|*) continue ;; esac
      cn="$(printf '%s' "${line}" | grep -oiE '[0-9]+ comandos' | grep -oE '^[0-9]+' | head -1 || true)"
      an="$(printf '%s' "${line}" | grep -oiE '[0-9]+ agentes' | grep -oE '^[0-9]+' | head -1 || true)"
      sn="$(printf '%s' "${line}" | grep -oiE '[0-9]+ skills' | grep -oE '^[0-9]+' | head -1 || true)"
      kn="$(printf '%s' "${line}" | grep -oiE '[0-9]+ knowledge bases' | grep -oE '^[0-9]+' | head -1 || true)"
      if [ -n "${cn}" ] && [ "${cn}" != "${cmd}" ]; then
        violation "SOFT" "${f}" "contagem composta de comandos divergente da SSOT: '${cn} comandos' (esperado ${cmd}) — /meta:inventory"
      fi
      if [ -n "${an}" ] && [ "${an}" != "${agent}" ]; then
        violation "SOFT" "${f}" "contagem composta de agentes divergente da SSOT: '${an} agentes' (esperado ${agent}) — /meta:inventory"
      fi
      if [ -n "${sn}" ] && [ "${sn}" != "${skill}" ]; then
        violation "SOFT" "${f}" "contagem composta de skills divergente da SSOT: '${sn} skills' (esperado ${skill}) — /meta:inventory"
      fi
      if [ -n "${kn}" ] && [ "${kn}" != "${kb}" ]; then
        violation "SOFT" "${f}" "contagem composta de KBs divergente da SSOT: '${kn} knowledge bases' (esperado ${kb}) — /meta:inventory"
      fi
    done < <(grep -iE '[0-9]+ comandos,[^|]*[0-9]+ agentes,[^|]*[0-9]+ [Kk]nowledge [Bb]ases' "${f}" 2>/dev/null)

    # 'N agentes especializados' / 'N agentes IA' — forma BARE de total-atual (sem
    # âncora 'em categorias'/total/composto, que as regras acima já cobrem). É campo
    # minado de FALSO-POSITIVO → guarda densa em DUAS camadas:
    #   (1) pula tabelas (|) e linhas de ORQUESTRAÇÃO/EXECUÇÃO/CRIAÇÃO
    #       (paralel|frota|fan-out|simultân|supervision|trabalhando|criad);
    #   (2) SÓ considera linhas com MARCADOR de total-atual — 'especializados' OU ' IA'
    #       (com ou sem '**' do markdown). É o marcador que separa "49 agentes
    #       especializados/IA" [inventário-atual] de: "os 49 agentes usavam Cursor"
    #       [histórico], "5 agentes — frameworks" [breakdown por categoria],
    #       "(20 agentes)" [contagem por-categoria], "49 agentes / 4 skills" [changelog],
    #       "8 agentes · 1.2M tokens" [métrica de run] — nenhum traz o marcador.
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      case "${line}" in [[:space:]]*\|*|\|*) continue ;; esac
      if grep -qiE 'paralel|orquestração de workers|orquestração paralela|orchestrator-worker|frota|fan-out|simultân|supervision|trabalhando|criad' <<< "${line}"; then continue; fi
      # '(N agentes)' parentético = contagem POR-CATEGORIA/breakdown (ex.: header
      # 'AGENTES ESPECIALIZADOS (3 agentes)'), não total — pula mesmo com marcador.
      if grep -qE '\([0-9]+ agentes\)' <<< "${line}"; then continue; fi
      grep -qiE 'agentes especializados|agentes\*{0,2} (de )?IA' <<< "${line}" || continue
      n="$(printf '%s' "${line}" | grep -oiE '[0-9]+ agentes' | grep -oE '^[0-9]+' | head -1 || true)"
      if [ -n "${n}" ] && [ "${n}" != "${agent}" ]; then
        violation "SOFT" "${f}" "contagem-total de agentes divergente da SSOT: '${n} agentes (especializados/IA)' (esperado ${agent}) — /meta:inventory"
      fi
    done < <(grep -iE '[0-9]+ agentes' "${f}" 2>/dev/null)

    # 'N skills' — forma BARE do total (sem 'comandos'/'agentes' companheiros na mesma
    # frase, que os padrões compostos acima já cobrem). Achado PR #517: 'N skills'
    # driftou em docs/INDEX.md e na KB de identidade SEM nenhum feeder disparar — a
    # única forma composta ('N comandos, M agentes, P skills, K knowledge bases') exige
    # as QUATRO contagens juntas, e a prosa real usa 'skills' isolado ('**11 skills**
    # em `.claude/skills/`', '5 skills de orquestração'). ÂNCORA obrigatória — 'skills'
    # sozinho é ruído comum demais em prosa ('soft skills', 'skills de comunicação do
    # time') para o SOFT confiar sem marcador; exige '.claude/skills/' OU 'skills de
    # orquestração' na MESMA linha — as duas formas que o corpus usa de fato para o
    # total. Guarda anti-tabela: a forma tabular tem feeder PRÓPRIO logo abaixo (o
    # valor não é a 1ª palavra da linha ali, então esta guarda não competiria).
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      case "${line}" in [[:space:]]*\|*|\|*) continue ;; esac
      grep -qE '\.claude/skills/|skills de orquestração' <<< "${line}" || continue
      n="$(printf '%s' "${line}" | grep -oiE '[0-9]+ skills' | grep -oE '^[0-9]+' | head -1 || true)"
      if [ -n "${n}" ] && [ "${n}" != "${skill}" ]; then
        violation "SOFT" "${f}" "contagem-total de skills divergente da SSOT: '${n} skills' (esperado ${skill}) — /meta:inventory"
      fi
    done < <(grep -iE '[0-9]+ skills' "${f}" 2>/dev/null)

    # 'Knowledge Bases (N documentos...)' — forma PARENTÉTICA INVERTIDA (substantivo
    # ANTES do número; achado PR #517, a 2ª classe que escapou). Âncora 'documentos'
    # logo após o número — não 'arquivos': esse termo tem semântica DIFERENTE em
    # sítios reais (.claude/commands/warm-up.md, docs/INDEX.md usam '(N arquivos,
    # incl. index)' = contagem de ARQUIVO físico, +1 pelo próprio index.md — não o
    # total de KBs do inventário). Casar 'arquivos' também flagaria essa forma
    # legítima como falso-positivo.
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      n="$(printf '%s' "${line}" | grep -oiE 'knowledge bases \([0-9]+ documentos' | grep -oE '[0-9]+' | head -1 || true)"
      [ -z "${n}" ] && continue
      if [ "${n}" != "${kb}" ]; then
        violation "SOFT" "${f}" "contagem-total de KBs divergente da SSOT: 'Knowledge Bases (${n} documentos)' (esperado ${kb}) — /meta:inventory"
      fi
    done < <(grep -iE 'knowledge bases \([0-9]+ documentos' "${f}" 2>/dev/null)

    # FORMA INVERTIDA em TABELA rótulo→valor (achado PR #517, a mesma 2ª classe): o
    # número é a 2ª CÉLULA, não a 1ª palavra da linha — por isso as guardas anti-
    # tabela das frases acima (que pulam TODA linha '|') não competem aqui, e esta é
    # a única forma que PRECISA da linha '|' para disparar. Rótulos restritos aos 4
    # canônicos (forma curta e longa de comandos/agentes) para não colidir com
    # tabelas de BREAKDOWN que reusam a palavra em métrica de FROTA/RUN (ex.: '|
    # Agentes | 36 (9 scan + 27 juízes) |' — vive hoje só em docs/analysis/, já
    # isento pelo escopo, mas a restrição de rótulo vale por doutrina, não por sorte
    # de escopo). Extrai o PRIMEIRO inteiro da célula de valor — mesma doutrina do
    # '(N total)' parentético acima.
    while IFS= read -r line; do
      [ -z "${line}" ] && continue
      lbl=""
      case "${line}" in
        '| Comandos invocáveis |'*|'| Comandos |'*)   lbl="cmd" ;;
        '| Agentes especializados |'*|'| Agentes |'*) lbl="agent" ;;
        '| Skills |'*)                                lbl="skill" ;;
        '| Knowledge Bases |'*)                        lbl="kb" ;;
        *) continue ;;
      esac
      n="$(printf '%s' "${line}" | cut -d'|' -f3 | grep -oE '[0-9]+' | head -1 || true)"
      [ -z "${n}" ] && continue
      case "${lbl}" in
        cmd)   [ "${n}" != "${cmd}" ]   && violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT (forma tabela): '${n}' (esperado ${cmd}) — /meta:inventory" ;;
        agent) [ "${n}" != "${agent}" ] && violation "SOFT" "${f}" "contagem-total de agentes divergente da SSOT (forma tabela): '${n}' (esperado ${agent}) — /meta:inventory" ;;
        skill) [ "${n}" != "${skill}" ] && violation "SOFT" "${f}" "contagem-total de skills divergente da SSOT (forma tabela): '${n}' (esperado ${skill}) — /meta:inventory" ;;
        kb)    [ "${n}" != "${kb}" ]    && violation "SOFT" "${f}" "contagem-total de KBs divergente da SSOT (forma tabela): '${n}' (esperado ${kb}) — /meta:inventory" ;;
      esac
    done < <(grep -E '^\|[[:space:]]*(Comandos invocáveis|Comandos|Agentes especializados|Agentes|Skills|Knowledge Bases)[[:space:]]*\|' <<< "${tables}")

    # ── FORMAS 2026-08-12 (achado /meta:context-freshness) ────────────────────────────────
    # O `codebase-guide.md` afirmava 99 comandos (SSOT: 102) em TRÊS formas, e NENHUMA casava
    # com os feeders acima. Os contextos SEMPRE estiveram no escopo do `_find` — a cegueira era
    # de VOCABULÁRIO, não de alcance (hipótese "está fora do escopo" foi MEDIDA e caiu).
    # Terceira vez que esta regra falha pela forma da frase (PR #517, 2026-08-03, agora).
    # [[guarda-por-lista-falha-pelo-vocabulario]]

    # (a) INVERTIDA COM 'invocáveis': 'Comandos — 99 invocáveis em 10 categorias'.
    #     O separador (travessão/dois-pontos/hífen) põe o número DEPOIS do substantivo, e o
    #     feeder canônico exige '[0-9]+ comandos invocáveis'. Âncora mantida em 'invocáveis',
    #     que o cabeçalho desta regra já declara marcador de TOTAL (nunca por-categoria).
    while IFS= read -r n; do
      if [ -n "${n}" ] && [ "${n}" != "${cmd}" ]; then
        violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT (forma invertida com separador): '${n} invocáveis' (esperado ${cmd}) — derive de inventory.md (/meta:inventory)"
      fi
    done < <(grep -oiE 'comandos[[:space:]]*(—|–|:|-)[[:space:]]*[0-9]+[[:space:]]+invocáveis' "${f}" 2>/dev/null | grep -oE '[0-9]+')

    # (b) CONJUNTIVA: '51 agentes e 99 comandos' / '102 comandos e 51 agentes'.
    #     Dois substantivos de inventário ligados por 'e' formam frase-de-total — é o que
    #     distingue de 'N comandos' cru, que esta regra NÃO checa por gerar falso-positivo.
    #
    #     JUNTA POR PARÁGRAFO (awk RS=""), não o arquivo inteiro. As duas coisas importam:
    #     (1) o sítio fundador atravessa a quebra de linha — `...51 agentes e 99` numa linha,
    #         `comandos"` na seguinte —, e `grep` linha-a-linha NÃO o alcança;
    #     (2) juntar o ARQUIVO todo (a 1ª versão usava `tr`) cola afirmações INDEPENDENTES e
    #         distantes numa falsa frase-de-total: 'tinha 40 agentes' num parágrafo + 'e 12
    #         comandos foram removidos' noutro viravam acusação. Medido pelo Elenxo, não suposto.
    #     O parágrafo é a menor unidade que contém a frase real sem colar as alheias.
    #
    #     ALTERNATIVAS EXPLÍCITAS, sem cross-product: `(agentes…e…comandos)|(comandos…e…agentes)`.
    #     O alternation ingênuo `(agentes|comandos) e (comandos|agentes)` casava também
    #     'N comandos e M comandos' — e aí o grep do OUTRO substantivo não casava, a substituição
    #     saía 1 e, sob `set -euo pipefail`, MATAVA O LINT INTEIRO em silêncio (sem sumário, sem
    #     as regras seguintes). Disparável por prosa hard-wrapped comum. É a classe que o
    #     cabeçalho desta função (linhas ~1669) já documenta como curada — reincidida aqui.
    while IFS= read -r pair; do
      [ -z "${pair}" ] && continue
      # ANTI-DUPLICAÇÃO: se o par cabe INTEIRO numa linha, o feeder irmão (ordem canônica,
      # ~linha 1729) já o acusa — sem isto a mesma frase gera 4 violações em vez de 2.
      grep -qF "${pair}" "${f}" 2>/dev/null && continue
      # GUARDAS DE VOCABULÁRIO dos irmãos: breakdown em tabela e métrica de frota não são total.
      case "${pair}" in *'|'*) continue ;; esac
      grep -qiE 'paralel|frota|fan-out|simultân' <<< "${pair}" && continue
      an="$(printf '%s' "${pair}" | grep -oiE '[0-9]+[[:space:]]+agentes' | grep -oE '^[0-9]+' | head -1 || true)"
      cn="$(printf '%s' "${pair}" | grep -oiE '[0-9]+[[:space:]]+comandos' | grep -oE '^[0-9]+' | head -1 || true)"
      [ -n "${an}" ] && [ "${an}" != "${agent}" ] && \
        violation "SOFT" "${f}" "contagem-total de agentes divergente da SSOT (forma conjuntiva): '${an} agentes' (esperado ${agent}) — /meta:inventory"
      [ -n "${cn}" ] && [ "${cn}" != "${cmd}" ] && \
        violation "SOFT" "${f}" "contagem-total de comandos divergente da SSOT (forma conjuntiva): '${cn} comandos' (esperado ${cmd}) — /meta:inventory"
    done < <(awk 'BEGIN{RS="";ORS="\n"}{gsub(/\n/," ");print}' "${f}" 2>/dev/null \
             | grep -oiE '[0-9]+[[:space:]]+agentes[[:space:]]+e[[:space:]]+[0-9]+[[:space:]]+comandos|[0-9]+[[:space:]]+comandos[[:space:]]+e[[:space:]]+[0-9]+[[:space:]]+agentes' || true)

    # (c) LINHA 'Total' DE TABELA: '| **Total** | | **99** |'.
    #     'Total' não diz de QUÊ, então não dá para escolher a SSOT certa — e por isso a
    #     comparação é contra o CONJUNTO dos totais conhecidos: bate com algum ⇒ cala; não bate
    #     com NENHUM ⇒ acusa. Conservador de propósito (um 'Total: 51' numa tabela de comandos
    #     passa, porque 51 é o total de agentes) — falso-NEGATIVO é aceitável aqui, falso-POSITIVO
    #     não, e uma guarda que pune quem obedece ensina a ignorar a guarda.
    #     ⚠️ O `grep` abaixo é CASE-SENSITIVE e isso é LOAD-BEARING, não descuido — o pré-filtro
    #     (linha ~1976) casa com `-i`, então `| TOTAL |` maiúsculo CHEGA aqui e morre no feeder.
    #     Sem esta assimetria, DOIS sítios reais viram falso-positivo na hora:
    #       · `.claude/validation/orchestration-smoke-test.md` → `| **TOTAL** | **49** |`
    #       · `docs/evolution/research/kg-read-leg-2026-08/SYNTHESIS.md` → `| **TOTAL** | | **1/9** |`
    #     O `49` não bate com nenhuma SSOT, e o `1/9` seria parseado como `1` pelo `head -1`.
    #     Quem for "harmonizar o case entre pré-filtro e feeder" — movimento natural, já que o
    #     cabeçalho declara o pré-filtro SUPERSET — dispara os dois. Harmonize só junto com uma
    #     âncora de célula puramente numérica.
    #     ⚠️ CORREÇÃO DE UMA MEDIÇÃO MINHA: a 1ª redação dizia "só 3 arquivos têm '| Total |' no
    #     repo inteiro". FALSO — o grep original era case-sensitive e não viu os dois acima. A
    #     frase justificava a regra com uma medição feita pela mesma régua enviesada que a regra
    #     usa, dentro de um commit que abria com "medição antes da regra". O Elenxo pegou.
    #     ⚠️ VOCABULÁRIO DA POPULAÇÃO (2026-10-20, falso-positivo medido na main): a 1ª redação
    #     pegava o 1º inteiro de QUALQUER linha 'Total' — e numa tabela de CUSTO
    #     (`docs/evolution/research/chat-agent-isolation-2026-10/SYNTHESIS.md`,
    #     `| **Total** | | **8.749.759** | **122** | …`, coluna 'Tokens') o `grep -oE '[0-9]+'`
    #     cortava o separador de milhar e lia `8`, que não bate com SSOT nenhuma ⇒ acusação.
    #     Dois defeitos, duas curas, nenhuma isenção de arquivo:
    #       (1) 'Total' só é total de INVENTÁRIO quando o NOME DA POPULAÇÃO vem junto — no
    #           cabeçalho da coluna do valor (`| Categoria | Comandos |`) OU na própria célula
    #           (`| **Total** | **117 comandos** |`). Sem população nomeada, 'Total' é de outra
    #           grandeza (tokens, minutos, R$) e a regra não tem o que comparar;
    #       (2) o número é o TOKEN inteiro, com separador de milhar (`8.749.759` → 8749759,
    #           nunca 8) — contagem lida pela metade é a mesma mentira por outro caminho.
    #     A comparação continua contra o CONJUNTO (o conservadorismo acima fica intacto); só a
    #     elegibilidade da linha estreitou, e por vocabulário, não por nome de arquivo.
    #     O case-sensitive de 'Total' (acima) segue LOAD-BEARING. O awk é POSIX (sem `{n}`).
    while IFS= read -r n; do
      [ -z "${n}" ] && continue
      case "${n}" in
        "${cmd}"|"${agent}"|"${skill}"|"${kb}") : ;;
        *) violation "SOFT" "${f}" "linha 'Total' de tabela com valor que não bate com nenhuma contagem da SSOT: '${n}' (comandos ${cmd} · agentes ${agent} · skills ${skill} · KBs ${kb}) — /meta:inventory" ;;
      esac
    done < <(awk '
      function is_pop(t) { t = tolower(t); return (t ~ /comandos|agentes|skills|knowledge[ \t]+bases|kbs/) }
      /^\|[ \t:|-]+\|[ \t]*$/ && prev ~ /^\|/ { hdr = prev; prev = $0; next }
      !/^\|/ { hdr = ""; prev = $0; next }
      /^\|[ \t]*(\*\*)?Total(\*\*)?[ \t]*\|/ {
        nc = split($0, c, "|"); nh = split(hdr, h, "|")
        for (i = 3; i < nc; i++) {
          if (!match(c[i], /[0-9]+([.,][0-9][0-9][0-9])*/)) continue
          tok = substr(c[i], RSTART, RLENGTH)
          if (is_pop(c[i]) || (i <= nh && is_pop(h[i]))) { gsub(/[.,]/, "", tok); print tok }
          break
        }
      }
      { prev = $0 }
    ' <<< "${tables}")
  # PRÉ-FILTRO (perf, 2026-07-13): só varre .md que CONTÊM uma frase-de-contagem candidata.
  #   Antes: 750 arquivos × ~8 greps/arquivo (esta é ~50% do tempo total do lint); ~90% dos .md
  #   não têm número+substantivo-de-inventário → puro overhead. O pattern abaixo é SUPERSET de
  #   TODAS as 8 patterns internas (comandos|agentes|knowledge bases|categorias|skills; '\+?' cobre
  #   a forma aproximada 'N+ comandos'; '(N total' cobre a parentética) → nenhum arquivo candidato
  #   é excluído: comportamento IDÊNTICO (arquivo sem match não geraria violação alguma).
  #   'xargs -r' evita rodar grep quando _find não emite nada (ex.: ONLY_PATH fora das raízes).
  #   ⚠️ INVARIANTE QUEBRADA E RESTAURADA (2026-08-03): os feeders de forma INVERTIDA
  #   (substantivo ANTES do número — `| Skills | 14 |` e `Knowledge Bases (87 documentos)`)
  #   nasceram sem alternativa correspondente aqui. O pattern antigo exigia
  #   `[0-9]+ <substantivo>`, então um arquivo que só tivesse a forma invertida era
  #   EXCLUÍDO antes de chegar ao feeder — cego por construção. Só era visto quando o
  #   arquivo tinha, por acaso, também uma frase em prosa (foi o caso do getting-started,
  #   que mascarou o furo). Duas fixtures BAD não dispararam e expuseram isto.
  #   O superset acima é PROMESSA VERIFICÁVEL: feeder novo exige alternativa nova aqui.
  #   ⚠️ LIMITE DECLARADO (2026-08-12) — a promessa vale LINHA-A-LINHA, e o feeder conjuntivo
  #   passou a ler por PARÁGRAFO (awk RS=""). Um par cuja metade não caiba em nenhuma linha
  #   isolada (ex.: '…44\nagentes e 99\ncomandos') não casa nenhuma alternativa e o arquivo é
  #   excluído antes do feeder. O sítio fundador escapa disso porque tem '51 agentes' inteiro
  #   numa linha — verificado, não presumido. Dizer isto em voz alta é a alternativa honesta a
  #   afirmar um superset que o `grep` linha-a-linha estruturalmente não pode entregar; fingir
  #   cobertura seria a própria classe que esta regra veio curar.
  done < <(_find "${CLAUDE_DIR}" "${REPO_ROOT}/docs" -name "*.md" -print0 2>/dev/null \
    | xargs -0 -r grep -lZ -iE '[0-9]+\+?[[:space:]]+(comandos|agentes|knowledge[[:space:]]+bases|categorias|skills)|\([0-9]+[[:space:]]+total|^\|[[:space:]]*(comandos|comandos[[:space:]]+invocáveis|agentes|agentes[[:space:]]+especializados|skills|knowledge[[:space:]]+bases)[[:space:]]*\||(comandos|agentes|skills|knowledge[[:space:]]+bases)[[:space:]]*\([0-9]|comandos[[:space:]]*(—|–|:|-)[[:space:]]*[0-9]|^\|[[:space:]]*\*{0,2}total\*{0,2}[[:space:]]*\|' 2>/dev/null)
}

# ===========================================================================
# REGRA 17 — Frontmatter: valor escalar com ': ' não-aspado [HARD]
# previne: YAML de frontmatter quebrado por escalar com ': ' não-aspado
#   Causa-raiz do "metadata dropada" no Claude Code (YAML: "mapping values are
#   not allowed here"): um valor de frontmatter NÃO-aspado contendo ': '
#   (dois-pontos-espaço) — ex.: `description: Foo (ex: bar)`. Quebrou 22 artefatos
#   e passou batido pelo lint (grep não parseia YAML). Guarda determinística (awk,
#   sem dependência → vale igual em pre-commit e CI). Validação YAML COMPLETA é do
#   `claude plugin validate` (fluxo de plugin); esta regra cobre a classe que de fato bate.
# ===========================================================================
check_frontmatter_scalar_colon() {
  local f badln rows
  while IFS= read -r -d '' f; do
    grep -q '^---$' <<< "$(head -1 "${f}")" || continue   # só arquivos com bloco de frontmatter
    # Variável, nunca `awk | while`: no pipe o corpo roda num subprocesso, a HARD imprime e não conta (SAC-1645). E nunca
    # `done < <(awk …)`: ali o awk que falha passa calado.
    rows="$(awk '
      NR==1 && $0=="---" { infm=1; next }
      infm && $0=="---"  { exit }
      infm {
        if (match($0, /^[[:space:]]*[A-Za-z_][A-Za-z0-9_-]*:[[:space:]]+/)) {
          val = substr($0, RLENGTH+1)
          sub(/[[:space:]]#.*$/, "", val)                 # remove comentário inline
          first = substr(val, 1, 1)
          if (first=="\047"||first=="\042"||first=="|"||first==">"||first=="["||first=="{"||first=="&"||first=="*"||first=="#") next
          if (index(val, ": ") > 0) print NR
        }
      }
    ' "${f}")"
    while IFS= read -r badln; do
      [ -n "${badln}" ] || continue
      violation "HARD" "${f}" "frontmatter linha ${badln}: valor escalar com ': ' não-aspado (quebra o YAML → metadata dropada no Claude Code; aspe o valor)"
    done <<< "${rows}"
  done < <(_find "${CLAUDE_DIR}/agents" "${CLAUDE_DIR}/commands" -name '*.md' ! -path '*/validation/fixtures/*' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 18 — Sem documentação versionada sob .claude/docs/ [HARD]
# previne: documentação versionada no lugar errado (.claude/docs/)
#   architecture.md §2: artefato invocável vive em .claude/; descrição/análise
#   vive em docs/ (raiz). .claude/docs/ é um ponto cego (não varrido pelas demais
#   regras), onde cruft stale/de-dialeto-errado se esconde. Esta guarda impede a
#   reacumulação. Insumos OPERACIONAIS de agentes (templates/regras) vão para
#   .claude/utils/ (ex.: c4-*.md), não .claude/docs/.
# ===========================================================================
check_no_claude_docs() {
  local d="${CLAUDE_DIR}/docs"
  [ -d "${d}" ] || return 0
  while IFS= read -r -d '' f; do
    violation "HARD" "${f}" "documentação sob .claude/docs/ — proibido (architecture.md §2: docs vivem em docs/; insumos de agente em .claude/utils/). Mova ou remova."
  done < <(_find "${d}" -name '*.md' -print0 2>/dev/null)
}

# ===========================================================================
# MODO --fix — propaga a SSOT para as frases-de-total divergentes
#   SEGURANÇA: cada sed casa a FRASE CANÔNICA INTEIRA e o backreference reproduz
#   as palavras-âncora (' comandos invocáveis', ' em N categorias', …). Nunca um
#   'sed s/85/86/' cego — um número solto (ano, '9 categorias' correto) jamais é
#   tocado. ESCOPO idêntico ao da detecção (inventory_scope_excluded). IDEMPOTENTE:
#   se já está na SSOT, o sed reescreve para o mesmo valor → bytes idênticos.
# ===========================================================================
_apply_fix_file() {            # $1=arquivo  $2=programa sed -E
  local file="$1" prog="$2"
  local tmp; tmp="$(mktemp)"
  sed -E "${prog}" "${file}" > "${tmp}" 2>/dev/null || { rm -f "${tmp}"; return; }
  if ! diff -q "${file}" "${tmp}" >/dev/null 2>&1; then
    while IFS= read -r dline; do
      FIX_LOG+=("${file#${REPO_ROOT}/}: ${dline}")
    done < <(diff "${file}" "${tmp}" | grep -E '^[<>]' || true)
    cat "${tmp}" > "${file}"
    FIXED_FILES=$(( FIXED_FILES + 1 ))
  fi
  rm -f "${tmp}"
}

# --fix da REGRA 62. FUNÇÃO PRÓPRIA, não um bloco dentro de run_inventory_fixes: lá o
# `[ -n "${cmd}" ] || return 0` sai ANTES, então qualquer falha alheia do inventory.sh
# fazia o autofix do backlog sumir sem aviso e a R62 virar HARD manual (achado adversarial).
# E CONTABILIZA a escrita: mutar arquivo rastreado e o relatório dizer "nada a fazer" é
# behavior-over-declaration invertido dentro da própria ferramenta que a prega.
run_backlog_projection_fix() {
  [ "${IS_DERIVED}" -eq 0 ] || return 0
  # regime postmerge (SAC-626): o --fix não regenera a projeção no PR; quem a escreve é o escritor na main
  [ "${PROJECTION_MODE}" = postmerge ] && return 0
  local gen="${SCRIPT_DIR}/kg-backlog-project.sh" out="${REPO_ROOT}/docs/backlog.md"
  [ -f "${gen}" ] && [ -f "${out}" ] || return 0
  # temporário AO LADO do destino e troca por rename, nunca `cp` por cima (2026-11-13): o cp trunca o
  # backlog e o reescreve, e outra sessão no mesmo checkout lendo nessa janela pega o arquivo pela metade
  local tmp; tmp="$(mktemp "$(dirname -- "${out}")/.backlog.md.XXXXXX")" || return 0
  # o rc do gerador MANDA: ele agora recusa (exit 2) quando o radar falha, quando um grafo
  # enumerado sumiu do worktree, ou sem iconv. `[ -s ]` sozinho NÃO basta — a saída
  # destrutiva medida na revisão era PLAUSÍVEL (cabeçalho + "nada aberto"), não vazia.
  if bash "${gen}" --markdown > "${tmp}" 2>/dev/null && [ -s "${tmp}" ] \
     && ! diff -q "${out}" "${tmp}" >/dev/null 2>&1; then
    chmod --reference="${out}" "${tmp}" 2>/dev/null || chmod 644 "${tmp}"
    mv -f "${tmp}" "${out}"
    FIX_LOG+=("docs/backlog.md: projeção regenerada (REGRA 62)")
    FIXED_FILES=$(( FIXED_FILES + 1 ))
  fi
  rm -f "${tmp}"
}

run_inventory_fixes() {
  local env_out cmd agent cats agent_cats kb skill prog
  env_out="$(bash "${SCRIPT_DIR}/inventory.sh" --env 2>/dev/null || true)"
  cmd="$(printf '%s\n'   "${env_out}" | grep '^ONION_COMMANDS_TOTAL='     | cut -d= -f2)"
  agent="$(printf '%s\n' "${env_out}" | grep '^ONION_AGENTS_TOTAL='       | cut -d= -f2)"
  cats="$(printf '%s\n'  "${env_out}" | grep '^ONION_COMMAND_CATEGORIES=' | cut -d= -f2)"
  agent_cats="$(printf '%s\n' "${env_out}" | grep '^ONION_AGENT_CATEGORIES=' | cut -d= -f2)"  # ≠ cats
  kb="$(printf '%s\n'    "${env_out}" | grep '^ONION_KBS_TOTAL='          | cut -d= -f2)"
  skill="$(printf '%s\n' "${env_out}" | grep '^ONION_SKILLS_TOTAL='       | cut -d= -f2)"
  [ -n "${cmd}" ] || return 0

  # REGRA 8 — a SSOT é REGENERADA (nunca editada frase-a-frase); materializa a
  # verdade que as frases derivam. inventory.md é isento das reescritas seguintes.
  # regime postmerge (SAC-626): o inventory.md é do escritor pós-merge; as frases abaixo (fonte) seguem reescritas.
  # Temporário + troca só com rc 0 e saída não vazia: o redirect direto truncava o inventário quando o gerador falhava.
  if [ "${PROJECTION_MODE}" != postmerge ]; then
    local _inv_tmp; _inv_tmp="$(mktemp "${REPO_ROOT}/docs/onion/.inventory.md.XXXXXX")" || _inv_tmp=""
    if [ -n "${_inv_tmp}" ] && bash "${SCRIPT_DIR}/inventory.sh" --markdown > "${_inv_tmp}" 2>/dev/null && [ -s "${_inv_tmp}" ]; then
      chmod 644 "${_inv_tmp}"; mv -f "${_inv_tmp}" "${REPO_ROOT}/docs/onion/inventory.md"
    else rm -f "${_inv_tmp}"; fi
  fi

  # Mesmo conjunto de frases canônicas da detecção (REGRA 16). Frases com DUAS
  # contagens reescrevem ambas numa só substituição (o \N preserva o miolo/cauda).
  prog="s/[0-9]+( comandos invocáveis)/${cmd}\1/g"
  prog="${prog}; s/([0-9]+)( comandos[^.,|]*em )([0-9]+)( categorias)/${cmd}\2${cats}\4/g"
  prog="${prog}; s/([0-9]+)( agentes[^.,|]*em )([0-9]+)( categorias)/${agent}\2${agent_cats}\4/g"
  prog="${prog}; /^[[:space:]]*\|/! s/([0-9]+)( agentes[[:space:]]*[e,][[:space:]]*)([0-9]+)( comandos)/${agent}\2${cmd}\4/g"
  prog="${prog}; s/[0-9]+( [Kk]nowledge [Bb]ases)/${kb}\1/g"
  # Formatos AMPLIADOS (espelham a detecção da Regra 16):
  # (a) parentético '(N total)' — ancora no substantivo; '[^()]*' não atravessa o parêntese
  prog="${prog}; s/([Aa]gentes[^()]*\()[0-9]+( total)/\1${agent}\2/g"
  prog="${prog}; s/([Cc]omandos[^()]*\()[0-9]+( total)/\1${cmd}\2/g"
  # (b) aproximado 'N+ comandos|agentes' — preserva o '+'; '[^0-9-]' impede tocar ranges 'A-B+'
  #     (métrica de orquestração, ex.: '8-16+ agentes paralelos'). Risco residual: 'N+ agentes' SEM range
  #     em linha de orquestração não tem guarda 'paralel' por-linha (sed é global) → coberto pela revisão do diff.
  prog="${prog}; s/([^0-9-])[0-9]+(\+ comandos)/\1${cmd}\2/g"
  prog="${prog}; s/([^0-9-])[0-9]+(\+ agentes)/\1${agent}\2/g"
  # (c) composto 'N comandos, M agentes, P skills, K knowledge bases' — reescreve os 4 campos de uma vez
  prog="${prog}; s/[0-9]+( comandos, )[0-9]+( agentes, )[0-9]+( skills, )[0-9]+( [Kk]nowledge [Bb]ases)/${cmd}\1${agent}\2${skill}\3${kb}\4/g"
  # (d) BARE 'N agentes especializados/IA' — só formas SED-SEGURAS (sed é global, sem guarda
  #     por-linha): fim-de-linha/pontuação (não toca 'especializados criados'), 'especializados
  #     de IA', e '** IA' do markdown. As variantes amorfas (ex.: 'N agentes + matriz') ficam só
  #     na DETECÇÃO (SOFT avisa) + correção à mão. Marcador especializados/IA = anti-histórico.
  prog="${prog}; s/[0-9]+( agentes especializados)([.,;:)]|[[:space:]]*\$)/${agent}\1\2/g"
  prog="${prog}; s/[0-9]+( agentes especializados de IA)/${agent}\1/g"
  prog="${prog}; s/[0-9]+( agentes\*{0,2} IA)/${agent}\1/g"

  while IFS= read -r -d '' f; do
    inventory_scope_excluded "${f}" && continue
    _apply_fix_file "${f}" "${prog}"
  done < <(_find "${CLAUDE_DIR}" "${REPO_ROOT}/docs" -name "*.md" -print0 2>/dev/null)

  # CLAUDE.md vive na RAIZ do repo — FORA dos roots varridos (.claude/, docs/),
  # então o loop acima NÃO o alcança (a detecção R9 cobre suas contagens, não a
  # R16). Aplica o MESMO programa de frases canônicas + o fix de 'N skills' (forma
  # curta, seguro só aqui: ocorrência única canônica que espelha a R9 HARD).
  # ISENÇÃO OBRIGATÓRIA, e ela faltava: o laço acima honra inventory_scope_excluded, mas este
  # ramo tratava o CLAUDE.md da raiz FORA dele — violando o invariante declarado no cabeçalho
  # deste bloco ("o --fix NUNCA toca um arquivo que a detecção isenta").
  # DANO MEDIDO em revisão adversarial (2026-08-06), com diff: num repo `role: adopted`, o
  # CLAUDE.md da raiz é o doc de PRODUTO do cliente — a detecção corretamente o isenta, e o --fix
  # gravava nele a contagem de skills do ONION, transformando uma frase verdadeira sobre o produto
  # dele numa AFIRMAÇÃO FALSA. Corromper dado do adotante é pior que qualquer falso-positivo.
  if [ -f "${REPO_ROOT}/CLAUDE.md" ] && ! inventory_scope_excluded "${REPO_ROOT}/CLAUDE.md"; then
    _apply_fix_file "${REPO_ROOT}/CLAUDE.md" "${prog}; s/[0-9]+( skills)/${skill}\1/g"
  fi
}

# ===========================================================================
# REGRA 22 — Links relativos quebrados em docs/evolution/ e docs/knowledge-base/ [HARD]
# previne: link relativo quebrado em docs/evolution ou docs/knowledge-base
#   Origem: auditoria 2026-07-04 (alerta transversal nº 1) + Q_LINT_LINKS do KG —
#   o ritual de triagem (git mv → _processed/) quebra quem aponta pro arquivo
#   movido; 4 dos 16 achados confirmados eram exatamente isso.
#   Extensão 2026-07-13 (sinal de campo A2, dogfood pre-pr onion-guardrails): o
#   escopo cobria só docs/evolution/, então link quebrado em KB só era pego por
#   revisor semântico. Estendido a docs/knowledge-base/ — guardrail determinístico
#   de integridade de link de KB (categoria ONION-R1). Dry-run pré-fiação: 74 KBs,
#   0 quebrados, 0 falso-positivo → extensão segura.
#   Lições dos 3 falso-positivos REFUTADOS pelo juiz (viram requisitos):
#   - IGNORA conteúdo dentro de code fences ``` (E_J_FENCES — templates de
#     geração citam paths do arquivo GERADO, não deste);
#   - ACEITA link de diretório (D7-18 — link de coleção é legítimo; test -e).
#   Âncora (#...) é removida antes do teste; http(s)/mailto/absoluto/só-âncora
#   ficam fora do escopo. Determinístico, sem jq.
# ===========================================================================
# Scanner genérico — varre <base> e emite violação por link relativo que não
# resolve, com <hint> de correção específico do escopo. Reusado pelos dois checks.
_scan_relative_links() {
  local base="$1" hint="$2"
  [ -d "${base}" ] || return 0
  # Role-guard (sinal de campo 2026-07-16): o adotante NÃO vendoriza os docs core-only
  # (analysis/evolution/discussions/applying/materials/plans/onion) — um doc vendorizado (KB/comando)
  # que os referencia resolve no CORE, mas o alvo é ausente-por-desenho no adotante. Pular SÓ o
  # alvo-ausente que cai nesses prefixos; a checagem de link KB-interno (arquivo que DEVERIA existir)
  # continua ativa. No core (role: source) o guard é no-op (os docs existem).
  #
  # Extensão porta-de-framework (ADR onion-adr-family-repo-topology-2026-07 D4 + roles.yaml): um door
  # role-scoped (bundle 'standalone') SELA a meta-factory (commands/meta + agents/meta) e os verticais
  # não-base (design/development/quick commands; compliance/research agents; lint-selftest e demais
  # validações meta). KBs de doutrina embarcados citam esses arquivos por link — ausentes-por-desenho no
  # door, exatamente como os docs core-only. Só ATIVA quando o alvo está ausente ([ ! -e ] abaixo): num
  # adotante-cheio o alvo existe (nunca entra); no core (role: source) o guard nem roda. Backward-safe.
  local adopted=""; [ "${IS_DERIVED}" -eq 1 ] && adopted=1
  local f dir lineno target clean rel _rel_f
  while IFS= read -r -d '' f; do
    # ⚠️ INTAKE NÃO-CONFIÁVEL NÃO É DOC DESTA CASA — e isto nasceu de dano medido em 2026-10-02.
    # Um sinal de 2818 linhas chegou ao `inbox/` de um adotante trazendo um PATCH, com links
    # relativos escritos da perspectiva do arquivo ALVO (`../interface.md`, `./types.md`). Eles não
    # resolvem de `docs/evolution/inbox/` — e a regra, sendo HARD, deixou o gate do CORE vermelho
    # por conteúdo que o core não escreveu e não deve editar.
    # Consequência que torna isto buraco e não inconveniência: QUALQUER adotante passa a poder
    # travar o gate do core só mandando um sinal. Guarda que terceiro consegue disparar à distância
    # é superfície, não proteção.
    # ESCOPO: pula o 1º nível de `inbox/` e `inbound/` (a chegada). `_processed/` CONTINUA julgado —
    # ali o core já triou, o conteúdo virou registro desta casa, e link quebrado volta a ser dívida
    # nossa. É a mesma fronteira que o R15.2 usa: o corpo do sinal é DADO até ser absorvido.
    # A ISENÇÃO É POR PROCEDÊNCIA, NÃO POR PASTA — correção de Elenxo, 2026-10-02. A 1ª versão
    # isentava `inbox/` e `inbound/` em QUALQUER repo, e isso inverte o sentido no adotante:
    # `/meta:co-relay` diz, literalmente, que `inbox/` é "um sinal que O ADOTANTE ESCREVEU". Logo no
    # core `inbox/` é chegada de terceiro (isentar é certo) e no adotante é produção PRÓPRIA —
    # isentá-la lá desliga a guarda nos docs dele. O espelho vale para `inbound/`: no adotante é
    # chegada do core (isentar), no core nem existe.
    # `_processed/` SEMPRE julga: ali o conteúdo já foi triado e virou registro da casa.
    _rel_f="${f#"${REPO_ROOT}/"}"
    case "${_rel_f}" in
      docs/evolution/inbox/*/*|docs/evolution/inbound/*/*) : ;;   # subpasta (_processed/) → JULGA
      docs/evolution/inbox/*)
        # chegada de terceiro SÓ no core (IS_DERIVED=0); no adotante é autoria dele → julga
        [ "${IS_DERIVED}" -eq 0 ] && continue ;;
      docs/evolution/inbound/*)
        # chegada do core SÓ no adotante (IS_DERIVED=1); o core não tem este canal
        [ "${IS_DERIVED}" -eq 1 ] && continue ;;
    esac
    dir="$(dirname "${f}")"
    while IFS=$'\t' read -r lineno target; do
      [ -n "${target}" ] || continue
      clean="${target%%#*}"
      [ -n "${clean}" ] || continue
      if [ ! -e "${dir}/${clean}" ]; then
        if [ -n "${adopted}" ]; then
          rel="$(realpath -m --relative-to="${REPO_ROOT}" "${dir}/${clean}" 2>/dev/null)"
          case "${rel}" in
            docs/analysis/*|docs/evolution/*|docs/discussions/*|docs/applying/*|docs/materials/*|docs/plans/*|docs/onion/*) continue ;;
            # meta-factory + verticais não-base selados num door role-scoped (ausente-por-desenho)
            .claude/commands/meta/*|.claude/commands/design/*|.claude/commands/development/*|.claude/commands/quick/*) continue ;;
            .claude/agents/meta/*|.claude/agents/compliance/*|.claude/agents/research/*) continue ;;
            .claude/validation/lint-selftest.sh|.claude/validation/federation-*|.claude/validation/kg-*|.claude/validation/graph.sh|.claude/validation/constellation-map.sh|.claude/validation/diary-index.sh|.claude/validation/a2a-*|.claude/validation/trust-topology-check.sh|.claude/validation/lint-design-tokens.sh) continue ;;
          esac
        fi
        violation "HARD" "${f}" "link relativo quebrado (linha ${lineno}): '${target}' não resolve — ${hint}"
      fi
    done < <(awk '
      /^[[:space:]]*```/ { fence = !fence; next }
      fence { next }
      {
        line = $0
        while (match(line, /\]\(([^)]+)\)/)) {
          tgt = substr(line, RSTART + 2, RLENGTH - 3)
          line = substr(line, RSTART + RLENGTH)
          if (tgt ~ /^(https?|mailto):/) continue
          if (tgt ~ /^\//) continue
          if (tgt ~ /^#/) continue
          printf "%d\t%s\n", NR, tgt
        }
      }
    ' "${f}")
  done < <(_find "${base}" -name '*.md' -print0 2>/dev/null)
}

check_evolution_links() {
  _scan_relative_links "${REPO_ROOT}/docs/evolution" \
    "alvo movido para _processed/? atualize o link junto com o git mv"
}

check_knowledge_base_links() {
  _scan_relative_links "${REPO_ROOT}/docs/knowledge-base" \
    "KB movida/renomeada? atualize o link (a integridade de SSOT é gate, não só revisão semântica)"
}

# ===========================================================================
# REGRA 26 — Pesquisa nasce em KG, não morre em prosa [HARD]
# previne: pesquisa morrendo em prosa, sem .kg.yaml irmão (não nasce no grafo)
#   Toda pasta docs/evolution/research/<tema>/ com SYNTHESIS.md exige um <tema>.kg.yaml
#   irmão (doutrina 2026-07-17, born-in-KG — o antídoto do "17/7/2": a contagem de
#   achados vira consultável pelo radar, não re-derivável da prosa). Legadas pré-doutrina
#   sem KG = DEBITO DE MIGRACAO nomeado na allowlist (nao anistia silenciosa — sai da lista
#   quando migrar). Origem: 1a pesquisa nascida em KG (research/whatsapp-api-2026-07).
# ===========================================================================
check_research_kg() {
  # GATE POR RELEVÂNCIA sob --only — ver o racional em check_role_bundle_sync (mesmo Elenxo).
  if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in */docs/evolution/research/*) : ;; *) return 0 ;; esac; fi
  local base="${REPO_ROOT}/docs/evolution/research"
  [ -d "${base}" ] || return 0
  local legacy=" federation-2026 knowledge-centric-ssot-2026 spec-as-code-evolution-2026 "
  local dir tema
  for dir in "${base}"/*/; do
    [ -f "${dir}SYNTHESIS.md" ] || continue
    tema="$(basename "${dir}")"
    if ! ls "${dir}"*.kg.yaml >/dev/null 2>&1; then
      case "${legacy}" in
        *" ${tema} "*) : ;;
        *) violation "HARD" "${dir}" "pesquisa sem .kg.yaml — toda pesquisa NOVA nasce em KG (nao morre em prosa; doutrina 2026-07-17). Modele e valide: bash .claude/validation/kg-radar.sh ${dir}<tema>.kg.yaml" ;;
      esac
    fi
  done
}

# ===========================================================================
# REGRA 29 — Gate de PROVENIÊNCIA INVERTIDO, com catraca [HARD + SOFT]
# previne: relatório de análise órfão do grafo (nenhum nó o cita)
#   Espelho da REGRA 26 e do kg-radar. O radar pergunta "esta DECISÃO tem
#   origem?"; a R26 pergunta "esta PASTA de pesquisa tem .kg.yaml?". Falta a
#   terceira: "este DOCUMENTO existe no grafo?" — coberto = algum nó de algum
#   .kg.yaml o cita em trace:/evidence:.
#   Origem de campo: sinal de um adotante regulado 2026-07-20 (docs/evolution/inbox/_processed/
#   2026-07-20-gate-proveniencia-invertido.md) — a doutrina KG-SSOT tinha forcing
#   function só na LEITURA; nada impedia conhecimento de NASCER fora do grafo.
#   CATRACA (o que torna adotável): passivo no baseline versionado = SOFT;
#   documento NOVO fora do baseline e sem nó = HARD; baseline que CRESCE = HARD.
#   Toda a lógica (escopo, exclusões, catraca) vive em kg-provenance-coverage.sh,
#   com o PORQUÊ de cada exclusão no cabeçalho de lá.
#   Agregação: a classe PASSIVO sai como UMA linha SOFT com a contagem (dezenas de
#   linhas idênticas afogariam as classes acionáveis); as demais, individualmente.
# ===========================================================================
check_kg_provenance_coverage() {
  local helper="${SCRIPT_DIR}/kg-provenance-coverage.sh"
  [ -f "${helper}" ] || return 0
  # Honra --only com a MESMA semântica do _find: alvo fora das raízes desta regra
  # → nada a varrer (é o que dá ao selftest O(fixtures × 1)).
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/docs/analysis/*|"${REPO_ROOT}"/docs/evolution/research/*|*/kg-coverage-baseline.txt) : ;;
      *) return 0 ;;
    esac
  fi
  local out passivo=0 sev tag path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    if [ "${tag}" = "PASSIVO" ]; then passivo=$(( passivo + 1 )); continue; fi
    violation "${sev}" "${REPO_ROOT}/${path}" "[proveniência-invertida/${tag}] ${msg}"
  done <<< "${out}"
  if [ "${passivo}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/kg-coverage-baseline.txt" \
      "[proveniência-invertida/PASSIVO] ${passivo} documento(s) de análise ainda sem nó no grafo, tolerados pelo baseline — a métrica de saúde é este número DIMINUINDO (detalhe: bash .claude/validation/kg-provenance-coverage.sh)"
  fi
}

# ===========================================================================
# REGRA 49 — Nó plane:PROD de alto impacto carrega VERIFICAÇÃO, com catraca [HARD + SOFT]
# previne: nó afirmando sobre produção sem nunca ter sido medido contra o vivo
#   Terceiro irmão da família de catraca (29 = documento existe no grafo; 42 = doutrina
#   carimbada e dentro do TTL; 49 = nó que AFIRMA SOBRE PRODUÇÃO foi medido alguma vez).
#   Origem: o kg-radar DETECTA frescor (STALE-MISSING/OLD/UNANCHORED) e PARA AÍ, como
#   "⚠ atenção, NÃO reprova" — logo o passivo CRESCE SEM LIMITE. Medido 2026-08-02:
#   53 nós vivos plane:PROD impact>=4 sem NENHUM verified_at.
#   O GATILHO É O DESENHO: esta regra nunca manda rodar /meta:kg-freshness — ela torna
#   RODÁ-LO a única forma de encolher o baseline. A cadência vem do trabalho, não do aviso.
#   LIMITE HONESTO (igual à 42): não checa se o carimbo é VERDADE, só que existe. Quem
#   testa a verdade é o worker do kg-freshness, contra o vivo.
#   Toda a lógica (escopo, catraca, fail-closed) vive em kg-verification-coverage.sh.
#   MEIA-VIDA POR CLASSE fica GATED (hoje 0 nós com carimbo vencido — regra sobre conjunto
#   vazio é cerimônia): `onion-adr-kg-halflife-2026-08` (core-only).
# ===========================================================================
check_kg_verification_coverage() {
  local helper="${SCRIPT_DIR}/kg-verification-coverage.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*/kg-verification-baseline.txt) : ;;
      *) return 0 ;;
    esac
  fi
  local out passivo=0 sev tag path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    if [ "${tag}" = "PASSIVO" ]; then passivo=$(( passivo + 1 )); continue; fi
    violation "${sev}" "${REPO_ROOT}/${path}" "[kg-verificacao/${tag}] ${msg}"
  done <<< "${out}"
  if [ "${passivo}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/kg-verification-baseline.txt" \
      "[kg-verificacao/PASSIVO] ${passivo} no(s) plane:PROD impact>=4 ainda sem verified_at, tolerados pelo baseline — a metrica de saude e este numero DIMINUINDO (/meta:kg-freshness mede, voce carimba)"
  fi
}

# ===========================================================================
# REGRA 42 — Gate de FRESCOR DOUTRINÁRIO, com catraca [HARD + SOFT]
# previne: afirmação sensível-ao-tempo sem carimbo ou fora do TTL
#   Irmão TEMPORAL da REGRA 29. A 29 fecha conhecimento nascendo FORA do grafo
#   (eixo ESPACIAL); esta fecha a afirmação doutrinária que EXPIROU EM SILÊNCIO
#   (eixo TEMPORAL). Ambas são declarado≠verificado — uma contra o grafo, outra
#   contra o TEMPO. Generaliza o STALE-OLD do kg-radar (verified_at vencido) de
#   NÓ de grafo para AFIRMAÇÃO de doutrina em prosa de KB.
#   Origem de campo (world-sync 2026-07-20/23): o cutoff do modelo é jan/2026; uma
#   KB dizendo "o lineup vigente é X" vira MENTIRA em julho sem uma linha do repo
#   mudar — e o world-sync achou tier acima do Opus, tetos errados e aspas
#   fabricadas em doutrina "que parecia fina". O gate NÃO checa a web (seria no-op
#   no CI); verifica que todo doc world-facing carrega verified_at (+ source) e que
#   a data não expirou — força re-verificação; quem re-verifica é a sessão.
#   Nível A (lista world-facing enumerada, o único eixo HARD): sem verified_at e
#   FORA do baseline = HARD; no baseline = SOFT (passivo); malformado/futuro = HARD
#   estrutural; > TTL = SOFT (re-verifique); relógio não-confiável degrada a idade
#   a SOFT. Nível B (rede lexical em docs/knowledge-base, SOFT-only): token gatilho
#   sem verified_at = SOFT. Toda a lógica (lista, TTL, relógio, catraca) vive em
#   doctrine-freshness.sh, com o PORQUÊ de cada pressuposto no cabeçalho de lá.
#   Agregação: PASSIVO e LEXICAL saem como UMA linha SOFT com a contagem (dezenas de
#   linhas idênticas afogariam as classes acionáveis); as demais, individualmente.
# ===========================================================================
check_doctrine_freshness() {
  local helper="${SCRIPT_DIR}/doctrine-freshness.sh"
  [ -f "${helper}" ] || return 0
  # Honra --only: as raízes desta regra são a lista world-facing (docs/knowledge-base),
  # o baseline e o próprio helper. Alvo fora disso → nada a varrer (O(fixtures×1)).
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/docs/knowledge-base/*|*/doctrine-freshness-baseline.txt|"${helper}") : ;;
      *) return 0 ;;
    esac
  fi
  local out passivo=0 lexical=0 sev tag path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    case "${tag}" in
      PASSIVO) passivo=$(( passivo + 1 )); continue ;;
      LEXICAL) lexical=$(( lexical + 1 )); continue ;;
    esac
    violation "${sev}" "${REPO_ROOT}/${path}" "[frescor-doutrinário/${tag}] ${msg}"
  done <<< "${out}"
  if [ "${passivo}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/doctrine-freshness-baseline.txt" \
      "[frescor-doutrinário/PASSIVO] ${passivo} doc(s) world-facing ainda sem verified_at, tolerados pelo baseline — a métrica de saúde é este número DIMINUINDO (detalhe: bash .claude/validation/doctrine-freshness.sh)"
  fi
  if [ "${lexical}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/docs/knowledge-base" \
      "[frescor-doutrinário/LEXICAL] ${lexical} doc(s) em docs/knowledge-base usam linguagem sensível-ao-tempo sem verified_at — rede frágil, revise se algum afirma lineup/versão/GA e precisa de carimbo (detalhe: bash .claude/validation/doctrine-freshness.sh)"
  fi
}

# ===========================================================================
# REGRA 43 — Integridade do marcador kg: (proveniência virada p/ DENTRO) [HARD]
# previne: marcador kg: (born-in-graph) inconsistente com o grafo
#   Irmão INTERNO da REGRA 29. A 29 pergunta, de fora do grafo p/ dentro, "este
#   RELATÓRIO existe no grafo?" (algum nó o cita). Esta é de dentro da migalha/doc
#   p/ o grafo: "o grafo que esta migalha DECLARA ter nascido dela é REAL e são?".
#   Quem DECLARA `kg:` no frontmatter (migalha epistêmica ou doc de achado) tem de
#   apontar para um .kg.yaml que EXISTE, é .kg.yaml, e passa no kg-radar --integrity
#   E --schema. Pendurado/não-grafo/radar-reprova ⇒ HARD.
#   CRÍTICO (não é a catraca da 29): a AUSÊNCIA de `kg:` NÃO é violação — as ~72
#   migalhas existentes não declaram kg: e o gate nasce SILENCIOSO. missing != violation
#   ⇒ sem baseline/catraca (pô-los aqui repetiria o erro que a 29 existe p/ não repetir).
#   LIMITE HONESTO: investigação não-declarada é indetectável (pode não tocar o repo)
#   — disciplina + default-path (FASE write(KG) da onion-orchestration), NÃO este gate.
#   Origem: memória do maestro 2026-07-23 (radar sub-usado). Toda a lógica vive em
#   kg-born-marker.sh, com o PORQUÊ de cada pressuposto no cabeçalho de lá.
# ===========================================================================
check_kg_born_marker() {
  local helper="${SCRIPT_DIR}/kg-born-marker.sh"
  [ -f "${helper}" ] || return 0
  # Honra --only: as raízes desta regra são .claude/diary, docs/analysis e
  # docs/evolution/research. Alvo fora disso → nada a varrer (O(fixtures×1)).
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/.claude/diary/*|"${REPO_ROOT}"/docs/analysis/*|"${REPO_ROOT}"/docs/evolution/research/*) : ;;
      *) return 0 ;;
    esac
  fi
  local out sev tag path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[marcador-kg/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 44 — Integridade da escada de Automação Graduada [HARD]
# previne: classe sobe de degrau sem gate de promoção alcançável (rung-jump forjado)
#   Guarda a máxima do maestro "automação se conquista por ação provada":
#   nenhuma classe de ação sobe de degrau (HUMAN→MONITORED→DYNAMIC→AUTO) sem
#   gate de promoção ALCANÇÁVEL. Delega a ladder-integrity-check.sh (doutrina:
#   graduated-automation-ladder.md). Hoje: 6 HUMAN, 6 STRUCTURAL, 1 MONITORED, 2 MOAT (medido 2026-07-24).
check_ladder_integrity() {
  local helper="${SCRIPT_DIR}/ladder-integrity-check.sh"
  [ -f "${helper}" ] || return 0
  [ -n "${ONLY_PATH}" ] && return 0
  local out sev tag path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[escada-automacao/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 45 — Link vendorizado não aponta caminho core-privado, com catraca [HARD + SOFT]
# previne: link vivo em superfície vendorizada para caminho core-privado — morto no adotante
#   Nenhuma das 9 RAÍZES VENDORIZADAS (as mesmas do `want=` do /meta:adopt e do `roots=`
#   da REGRA 36) deve carregar link VIVO para
#   docs/{analysis,onion,evolution,discussions,applying,materials,plans} ou
#   .claude/{diary,sessions} — ausentes em TODO adotante. O link resolve no core e
#   o lint local passa, mas no adotante é morto (o bug de campo de uma adoção real:
#   link p/ .claude/diary reprovou DENTRO do repo dele; o do core não via).
#   Guard core-side que mecaniza "o adotante é o oráculo": força a conversão em
#   referência plain-text + GLOSS (a essência, fonte≠derivação com dimensão).
#   Catraca idêntica à REGRA 29 (passivo baselined = SOFT; novo = HARD; só encolhe),
#   agora ciente de ESCOPO: o baseline declara `# scope:` e, quando ele muda, a checagem
#   de crescimento é suspensa com SOFT visível — senão a catraca DEFENDERIA o ponto cego
#   que existe para expor (ampliar a varredura dispararia dezenas de CATRACA VIOLADA).
#   Toda a lógica vive em kb-vendored-link-check.sh.
#
#   HISTÓRICO DO PASSIVO (o docstring dizia "nasce com 101" muito depois de o número
#   morrer — `declarado ≠ verificado` dentro da própria guarda, achado 2026-08-03):
#     · nasceu com 101 na KB · drenado a 0 em 165e1e1 · escopo ampliado de 1 para 9
#       raízes em 2026-08-03, revelando 43 links que NENHUMA guarda via.
#   O baseline em 0 tinha DECLARADO VITÓRIA com o mesmo modo de falha vivo em 8 raízes
#   ao lado. Métrica de saúde = o número no CI diminuindo; leia-o, não este comentário.
# ===========================================================================
check_kb_vendored_links() {
  local helper="${SCRIPT_DIR}/kb-vendored-link-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/docs/knowledge-base/*|*/kb-vendored-link-baseline.txt) : ;;
      *) return 0 ;;
    esac
  fi
  local out passivo=0 sev tag path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    if [ "${tag}" = "PASSIVO" ]; then passivo=$(( passivo + 1 )); continue; fi
    violation "${sev}" "${REPO_ROOT}/${path}" "[link-vendorizado/${tag}] ${msg}"
  done <<< "${out}"
  if [ "${passivo}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/kb-vendored-link-baseline.txt" \
      "[link-vendorizado/PASSIVO] ${passivo} link(s) core-privado(s) em superfície VENDORIZADA (9 raízes, não só a KB), tolerados pelo baseline — a métrica de saúde é este número DIMINUINDO (migre link→plain-text+gloss; detalhe: bash .claude/validation/kb-vendored-link-check.sh)"
  fi
}

# ===========================================================================
# REGRA 32 — Página pública do grafo: números conferidos contra o mapa [HARD]
# previne: página pública do grafo com números que não batem com o mapa
#   A página /historia/grafo/ publica contagens do .kg.yaml em prosa e em
#   BARRAS. Número no site é promessa: se o grafo cresce e a página não, ela
#   mente para o público — e a barra mente pior que o número, porque o leitor
#   a lê sem conferir. Mesmo molde da REGRA 21 (site × inventário).
#   Guarda o QUANTITATIVO. O que ela NÃO guarda, e por isso está declarado no
#   comentário da própria página: a decisão EDITORIAL de não publicar rótulo de
#   nó. A REGRA 30 tampouco cobre isso (só barra nome comercial de parceiro) —
#   conteúdo estratégico é contenção humana, não mecânica. Registrado para que
#   ninguém confunda "o lint passou" com "é seguro publicar".
# ===========================================================================
check_site_graph_sync() {
  local page="${REPO_ROOT}/site/historia/grafo/index.html"
  local view="${SCRIPT_DIR}/kg-view.sh"
  local kg="${REPO_ROOT}/docs/onion/graph/federation-research-2026-06-reconciled.kg.yaml"
  [ -f "${page}" ] || return 0
  [ -f "${view}" ] && [ -f "${kg}" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${page}"|"${kg}") : ;; *) return 0 ;; esac
  fi
  local cov out
  cov="$(bash "${SCRIPT_DIR}/kg-provenance-coverage.sh" "${REPO_ROOT}" 2>/dev/null \
        | awk -F: '/Cobertos pelo grafo/ {gsub(/ /,"",$2); print $2}')"
  out="$(bash "${view}" "${kg}" --json 2>/dev/null | python3 -c '
import json,sys,re
d=json.load(sys.stdin)
page=open(sys.argv[1],encoding="utf-8").read()
cov=sys.argv[2]
truth={"nodes":d["node_count"],"edges":d["edge_count"],"orphans":d["orphans"]}
for k,v in d["by_status"].items(): truth["s:"+k]=v
for k,v in d["by_type"].items():   truth["t:"+k]=v
if cov: truth["coverage"]=int(cov)
bad=[]
seen=set()
for m in re.finditer(r"data-kg=\"([^\"]+)\"[^>]*>([0-9]+)<", page):
    key,claim=m.group(1),int(m.group(2)); seen.add(key)
    if key not in truth: bad.append(f"marcador data-kg=\"{key}\" nao existe no grafo")
    elif truth[key]!=claim: bad.append(f"pagina afirma {claim} para \"{key}\", o grafo tem {truth[key]}")
for k in truth:
    if k not in seen and k.startswith(("s:","t:")):
        bad.append(f"o grafo tem \"{k}\" ({truth[k]}) e a pagina nao mostra — composicao incompleta")
# barras: a largura precisa bater com a proporcao real (tolerancia 0.15pp)
tot_s=sum(d["by_status"].values()); tot_t=sum(d["by_type"].values())
TT={"confirmada":("s:confirmed",tot_s),"em aberto":("s:open",tot_s),"superada":("s:superseded",tot_s),
    "refutada":("s:refuted",tot_s),"encerrada":("s:done",tot_s),
    "afirmação":("t:claim",tot_t),"decisão":("t:decision",tot_t),"evidência":("t:evidence",tot_t),
    "pergunta":("t:question",tot_t),"entidade":("t:entity",tot_t),"artefato":("t:artifact",tot_t)}
for m in re.finditer(r"width:([0-9.]+)%[^\"]*\"\s+title=\"([^\"]+)\"", page):
    w,title=float(m.group(1)),m.group(2)
    if title in TT:
        key,tot=TT[title]
        exp=truth.get(key,0)/tot*100
        if abs(exp-w)>0.15:
            bad.append(f"barra \"{title}\" tem {w}%, o real e {exp:.2f}%")
print("\n".join(bad))
' "${page}" "${cov}")"
  [ -n "${out}" ] || return 0
  while IFS= read -r line; do
    [ -n "${line}" ] || continue
    violation "HARD" "site/historia/grafo/index.html" "[grafo-público] ${line} — regenere os números (bash .claude/validation/kg-view.sh ${kg#${REPO_ROOT}/} --json)"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 31 — Lente do grafo: DERIVADA e em paridade com o motor [HARD]
# previne: lente do grafo divergindo do motor que a deriva
#   Duas obrigações, porque são dois modos de falha distintos:
#   (a) DRIFT DE CONTEÚDO — a lente é gerada de um .kg.yaml; se o grafo mudou e
#       a lente não, ela vira relatório desatualizado com cara de atual (mesma
#       classe das REGRAS 8/21/24 sobre SSOT gerada).
#   (b) DRIFT DE PARSER — kg-view.sh reimplementa o parse do kg-radar.sh. Se os
#       dois saírem de sincronia, a lente mostra um grafo que o motor não vê:
#       mentira com autoridade de projeção. `--assert-parity` é o que torna
#       essa dívida admissível; sem ela, o desvio só apareceria num gráfico
#       errado meses depois.
# ===========================================================================
# ESCOPO STAGED DAS REGRAS DE LENTE (SAC-1127/KG-137, 2026-12-19). Medido no pre-commit de um diff mínimo: o lint leva
# 571 s e check_kg_view_sync (94,8 s) + check_kg_census_parity (82,0 s) varrem TODOS os grafos, embora cada um seja função
# do grafo + dos motores. Sob ONION_KG_INTEGRITY_STAGED=1 (exportado SÓ pelo .githooks/pre-commit; CI, lint à mão e
# pr-finalize não o têm, e rodam o corpus inteiro) elas julgam só os grafos/lentes staged. Motor, baseline ou este lint
# staged => corpus inteiro (a função mudou). Sem git ou sem índice legível => corpus inteiro (nunca verde por ausência).
# Saída: vazia e rc 1 = sem escopo (varrer tudo); rc 0 = lista (uma por linha, relativa à raiz; pode ser vazia).
_kg_staged_scope() {
  [ "${ONION_KG_INTEGRITY_STAGED:-}" = 1 ] || return 1
  local st
  st="$(git -C "${REPO_ROOT}" -c core.quotePath=false diff --cached --name-only --diff-filter=ACMR 2>/dev/null)" || return 1
  if grep -qE '^\.claude/validation/(kg-view\.sh|kg-radar\.sh|kg-census-parity-check\.sh|kg-census-parity-baseline\.txt|kg-fixture-paths\.sh|lint-artifacts\.sh|lib/status-factor\.awk)$' <<< "${st}"; then
    return 1
  fi
  printf '%s\n' "${st}" | grep -E '\.kg\.yaml$|-radar\.md$' || true
  return 0
}

check_kg_view_sync() {
  local gen="${SCRIPT_DIR}/kg-view.sh"
  [ -f "${gen}" ] || return 0
  local kg lens tmp out _scope_set _scoped=0
  if _scope_set="$(_kg_staged_scope)"; then _scoped=1; fi
  while IFS= read -r kg; do
    [ -n "${kg}" ] || continue
    lens="${kg%.kg.yaml}-radar.md"
    if [ -n "${ONLY_PATH}" ]; then
      case "${ONLY_PATH}" in "${kg}"|"${lens}") : ;; *) continue ;; esac
    fi
    if [ "${_scoped}" = 1 ]; then
      grep -qxF -e "${kg#"${REPO_ROOT}"/}" -e "${lens#"${REPO_ROOT}"/}" <<< "${_scope_set}" || continue
    fi
    # (b) PARIDADE DE PARSER — em TODO grafo, tenha lente ou não.
    #
    # ⚠️ A separação das duas obrigações estava escrita AQUI EM CIMA desde sempre, e o código não a
    # respeitava: o `[ -f "${lens}" ] || continue` vinha ANTES, então as duas dependiam da lente
    # existir. Passada adversarial mediu a consequência e ela é o pior caso possível — o gate
    # fiscalizava 1 de 58 grafos, e naquele 1 o defeito que este PR cura é INVISÍVEL: ele não tem
    # NENHUM nó `drifted`/`unverifiable`, e o único do corpus que tem não tem lente. Reintroduzindo
    # o defeito ORIGINAL inteiro na lente, o portão dizia `✅ paridade, 881 nós` e saía 0.
    #
    # A distinção real: (a) drift de CONTEÚDO compara a lente contra o grafo — sem lente não há o
    # que comparar, e o opt-in está certo. (b) drift de PARSER compara DOIS MOTORES sobre o mesmo
    # `.kg.yaml` — a lente não entra na conta, e exigir que ela exista era condição estranha à
    # pergunta. Custo medido da extensão: 58/58 verdes, 13s, zero falso-positivo.
    if ! out="$(bash "${gen}" "${kg}" --assert-parity 2>&1)"; then
      violation "HARD" "${kg}" "[lente/PARIDADE] kg-view.sh e kg-radar.sh discordam sobre o grafo — a projeção está mentindo (${out})"
      continue
    fi
    [ -f "${lens}" ] || continue           # (a) é opt-in: só cobra conteúdo de lente que existe
    # (a) drift de conteúdo
    tmp="$(mktemp)"
    if _gen_into "${tmp}" "${lens}" "${lens}" -- bash "${gen}" "${kg}" --markdown &&
       ! diff -q "${lens}" "${tmp}" >/dev/null 2>&1; then
      violation "$(_drift_sev)" "${lens}" "[lente/DRIFT] $(_drift_tag)lente desatualizada vs o grafo — regenere: bash .claude/validation/kg-view.sh ${kg#${REPO_ROOT}/} --markdown > ${lens#${REPO_ROOT}/}"
    fi
    rm -f "${tmp}"
  done < <(find "${REPO_ROOT}/docs" -name '*.kg.yaml' -type f 2>/dev/null | sort)
}

# ===========================================================================
# REGRA 30 — Segurança de PROJEÇÃO: nome comercial de membro privado não sai [HARD]
# previne: nome comercial de membro privado vazando em superfície pública
#   do repo privado [HARD]
#   Origem: incidente 2026-07-10 — o console PÚBLICO da federação vazou
#   "<nome> — CONFIDENCIAL" verbatim, porque o `name:` do members.yaml carrega
#   anotação INTERNA do maestro entre parênteses. A correção nasceu como
#   convenção LOCAL dentro de federation-console.sh (um split + comentário) e,
#   por viver só ali, não alcançava a PRÓXIMA superfície que projetasse para
#   fora — exatamente a forma de falha registrada em
#   .claude/diary/2026-07-20-admission-rule-blindspot.md (cláusula local não
#   alcança o próximo mecanismo). Esta regra é a promoção daquela convenção a
#   guarda compartilhada, com os pressupostos enumerados no próprio helper.
#   Termos são DERIVADOS de members.yaml (nunca hardcoded — nome de cliente no
#   script seria o próprio vazamento).
#   Hub de privacidade: as REGRAS 33 e 36 derivam desta (threat models distintos).
#   P7 (SAC-99, 2026-10-11): também IDS DE NÓ e CAMINHOS DE GRAFO de todo o corpus em docs/, com os
#   termos da fonte privada (P8, fora da árvore desde 2026-10-13) — o id e o caminho saem para as
#   projeções geradas de qualquer grafo.
# ===========================================================================
check_projection_safety() {
  local helper="${SCRIPT_DIR}/projection-safety.sh"
  [ -f "${helper}" ] || return 0
  # Honra --only com a MESMA semântica do _find (mantém o selftest O(fixtures × 1)).
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/site/*|"${REPO_ROOT}"/docs/onion/graph/*|*/federation-console.html|*/members.yaml|"${REPO_ROOT}"/docs/*.kg.yaml) : ;;
      *) return 0 ;;
    esac
  fi
  # ATENÇÃO (P3 — superfícies são enumeradas, não inferidas): federation-console.html
  # entrou nesta lista porque a 1ª versão da regra NÃO o auditava — e ele é servido
  # em console.onionevolve.com e foi JUSTAMENTE a superfície que vazou em 2026-07-10.
  # Toda superfície pública nova precisa ser acrescentada aqui à mão; o que não está
  # nesta linha é invisível para a guarda.
  local out sev tag path msg
  # SUPERFÍCIES PÚBLICAS — e num ADOTANTE FOLHA elas não são as mesmas. `docs/onion/graph/` e o
  # `federation-console.html` são públicos NO CORE, porque alimentam o console de KG e o mapa da
  # federação que vão para a web. No repo de um `role: adopted` nada disso é publicado: os grafos
  # dele são privados e nomear o próprio cliente ali é legítimo, não vazamento.
  # MEDIDO 2026-08-06: um adotante levou HARD por citar a MARCA DELE no grafo DELE, dentro do
  # repo DELE. `site/` FICA no escopo — um adotante pode publicar site, e aí a regra vale.
  local surfaces=("${REPO_ROOT}/site")
  if [ "${IS_LEAF}" -ne 1 ]; then
    # federation-map.md entrou em 2026-08-17: é projeção GERADA do members.yaml pelo MESMO graph.sh
    # que alimenta o console, e estava fora da lista — o console é auditado desde 07-10 e o irmão
    # dele nunca foi. Superfície enumerada erra pelo lado do que NINGUÉM acrescentou (P3).
    surfaces+=("${REPO_ROOT}/docs/onion/graph" "${REPO_ROOT}/docs/onion/federation-console.html"
               "${REPO_ROOT}/docs/onion/federation-map.md")
  fi
  out="$(bash "${helper}" --format tsv "${surfaces[@]}" 2>/dev/null || true)"
  # P7 (SAC-99, 2026-10-11): IDS DE NÓ e CAMINHOS DE GRAFO de todo o corpus em docs/. O id e o caminho são
  # o que as projeções geradas (índice de leitura do KG, backlog projetado) copiam de QUALQUER grafo, não só
  # dos de docs/onion/graph — e a varredura de conteúdo acima não os via (dano medido na onda O4: 4 ids e 1
  # grafo com o nome da pasta privada de um hub). Folha não entra: lá os grafos são do próprio adotante.
  if [ "${IS_LEAF}" -ne 1 ] && [ -d "${REPO_ROOT}/docs" ]; then
    out="${out}
$(bash "${helper}" --kg-identifiers --format tsv "${REPO_ROOT}/docs" 2>/dev/null || true)"
  fi
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[projeção/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 33 — Segurança de projeção no HISTÓRICO DE FEDERAÇÃO (mailbox-aware) [HARD]
# previne: nome privado vazando no histórico de federação (mailbox)
#   Irmã da REGRA 30, threat model DIFERENTE. A 30 guarda superfície PÚBLICA
#   (chapada: nenhum nome comercial). Esta guarda a coordenação CROSS-TENANT:
#   nome comercial de um membro no mailbox de OUTRO, ou em artefato compartilhado
#   (CHANGELOG/README lido por todos). Nome do próprio membro no próprio mailbox
#   é PERMITIDO — auditar chapado geraria 20 falso-positivos e a guarda morreria.
#   Exclui members.yaml (fonte) e _processed/ (entregue; a casa não reescreve o
#   passado — se re-projetado publicamente, a REGRA 30 pega no ponto de projeção).
#   Origem: a própria REGRA 30, ao varrer o outbox, achou o nome comercial de um adotante numa mensagem
#   entregue a um adotante multi-linhagem (cross-tenant real) — 2026-07-21.
# ===========================================================================
check_federation_projection() {
  local helper="${SCRIPT_DIR}/projection-safety.sh"
  local fed="${REPO_ROOT}/docs/evolution/federation"
  [ -f "${helper}" ] || return 0
  [ -d "${fed}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${fed}"/*|*/members.yaml) : ;; *) return 0 ;; esac
  fi
  local out sev tag path msg
  out="$(bash "${helper}" --federation --format tsv "${fed}" 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev tag path msg; do
    [ -n "${sev}" ] || continue
    violation "${sev}" "${REPO_ROOT}/${path}" "[federação/${tag}] ${msg}"
  done <<< "${out}"
}

# ===========================================================================
# REGRA 34 — Site: a derivação nunca vira fonte [HARD]
# previne: o build do site (derivação) entrando no git como se fosse fonte
#   HISTÓRIA: nasceu no ADR onion-adr-blog-publication-generator-2026-07 (D2) como
#   guarda de drift do migalhas-generate.sh (marcadores ONION:GEN). No cutover Astro
#   (F2 da reforma, 2026-08-25) o gerador foi aposentado — as superfícies viraram
#   build (site/src/ → site/dist/, gitignored) e o drift fonte×vivo passou ao
#   ops/deploy-site.sh --check (que builda por dentro; bancada própria). O que resta
#   para o lint é o litmus de source-vs-derivation.md virado estrutural no novo
#   pipeline: dist commitado = fonte paralela = HARD.
# ===========================================================================
check_migalhas_sync() {
  # CUTOVER 2026-08-25 (reforma do site, F2): o migalhas-generate.sh foi APOSENTADO —
  # as superfícies agora são build Astro (site/src/ → site/dist/, deployado por
  # ops/deploy-site.sh, que builda por dentro nos DOIS modos). A REGRA 34 muda de
  # roupa mantendo o espírito (derivação nunca vira fonte): o que reprova agora é
  # DERIVAÇÃO COMMITADA — dist/ (ou variação dist-*) tracked no git. O drift
  # fonte×vivo é responsabilidade do ops/deploy-site.sh --check (bancada própria,
  # run_deploy_site_selftests).
  # Sandbox/arquivo (sem .git — a bancada copia com cp -a): sem índice não há "tracked";
  # skip declarado, nunca abort — a 1ª versão rodava git aqui e MATAVA o lint inteiro
  # dentro do sandbox, silenciando todo check subsequente (pego pela bancada, 3 fixtures).
  [ -e "${REPO_ROOT}/.git" ] || return 0
  # Captura SEM pipe: `git | head` sob pipefail tomava SIGPIPE quando a saída passava do
  # buffer — e o veredito INVERTIA sob volume (quanto maior a derivação commitada, mais
  # fraco o veredito). Medido pela revisão adversarial: N=800 → HARD, N=1500 → SOFT.
  local tracked=""
  if ! tracked="$(git -C "${REPO_ROOT}" ls-files 'site/dist*')"; then
    violation "SOFT" "site/dist*" \
      "[migalhas/NAO-VERIFICADO] não consegui ler o índice git — a REGRA 34 declara que NÃO SABE (em vez de verde mudo)"
    return 0
  fi
  # here-string, NÃO pipe: `printf | head` movia o SIGPIPE do git p/ o printf e o
  # statement simples sob set -e MATAVA o lint inteiro com dist grande (rc=141 mudo,
  # 10 regras silenciadas — medido pela re-revisão com 1500 arquivos). O here-string
  # não tem processo escritor para levar SIGPIPE.
  tracked="$(head -5 <<< "${tracked}")"
  if [ -n "${tracked}" ]; then
    violation "HARD" "site/dist*" \
      "[migalhas/DERIVACAO-COMMITADA] o build do site (dist) está TRACKED no git — a derivação nunca vira fonte (fonte≠derivação). Remova do índice: git rm -r --cached site/dist* (primeiros: $(printf '%s' "${tracked}" | tr '\n' ' '))"
  fi
}

# ===========================================================================
# REGRA 35 — Site público não linka deep-link do repo PRIVADO (404 garantido) [HARD]
# previne: site público linkando deep-link de repo privado — 404 garantido
#   O repo onion-evolve é PRIVADO. Um link github.com/…/onion-evolve/(pull|commit|
#   blob|tree)/… em site/ dá 404 para todo visitante — a "prova viva" que não prova.
#   Origem: incidente recorrente — 5 commits de correção de link-404 (jul) + 7 links
#   vivos na home achados pelo MAESTRO usando o site (2026-07-22, declarado≠verificado
#   público). A prova público-segura é a página /historia/migalhas/provas/ (metadado
#   objetivo), nunca o PR cru. Turna a pega manual em trava permanente.
#   Nota: a HOME do próprio repo (github.com/marciocar/onion-evolve SEM /pull|commit|…)
#   é permitida — só os DEEP-LINKS que 404 são barrados.
# ===========================================================================
check_site_no_private_deeplinks() {
  local site="${REPO_ROOT}/site"
  [ -d "${site}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${site}"/*) : ;; *) return 0 ;; esac
  fi
  local f hits
  while IFS= read -r f; do
    [ -n "${f}" ] || continue
    hits="$(grep -oE 'github\.com/[^"/ ]+/onion-evolve/(pull|commit|blob|tree)/[^"() ]+' "${f}" 2>/dev/null | sort -u || true)"
    [ -n "${hits}" ] || continue
    while IFS= read -r h; do
      [ -n "${h}" ] || continue
      violation "HARD" "${f#${REPO_ROOT}/}" "[site/404-privado] deep-link p/ repo PRIVADO dá 404 no público: ${h} — aponte para /historia/migalhas/provas/ (prova público-segura)"
    done <<< "${hits}"
  done < <(find "${site}" -type f -not -path '*/dist*/*' -not -path '*/node_modules/*' \( -name '*.html' -o -name '*.xml' -o -name '*.md' -o -name '*.astro' \) 2>/dev/null | sort)
}

# ===========================================================================
# REGRA 36 — Superfície VENDORIZADA sem nome comercial de cliente [HARD]
# previne: nome comercial de cliente vazando em superfície vendorizada
#   O que /meta:adopt copia (.claude/{agents,commands,skills,utils,validation,
#   hooks} + docs/{meta-specs,knowledge-base,sdaal}) VIAJA para todo adotante.
#   Um nome comercial de um cliente ali chega na máquina de OUTRO cliente que
#   não o conhece — cross-tenant por adoção. Origem: o onboarding de um adotante-empresa
#   (2026-07-22) exigiu uma "cópia limpa"; o scrub permanente + esta guarda
#   fecham o gate de uma vez, em vez de um scrub que alguém tem que lembrar.
#   Termos DERIVADOS do members.yaml (nunca hardcoded — nome no script é o
#   próprio vazamento), MENOS os marcadores (CONFIDENCIAL/PRIVADO são vocabulário
#   das guardas, legitimamente vendorizado). Fixtures isentas.
# ===========================================================================
check_vendored_surface_clean() {
  local helper="${SCRIPT_DIR}/projection-safety.sh"
  [ -f "${helper}" ] || return 0

  # ADOTANTE FOLHA (role: adopted) NÃO é sujeito desta regra — correção de campo, não conveniência.
  # A regra existe porque a superfície `.claude/` do CORE (e de um HUB) VIAJA para outros repos:
  # nome de cliente ali é vazamento cross-tenant. Um adotante `role: adopted` é FOLHA — nada sai
  # dele — e sua `.claude/skills/<marca>-design/` é artefato PRÓPRIO, não vendor.
  # O defeito era CIRCULAR: no adotante o `members.yaml` é o VENDORIZADO do core, então a regra
  # derivava dali o nome do próprio dono e o acusava de vazar consigo mesmo.
  # MEDIDO 2026-08-06, atualizando um adotante do pin d9c447f para 0c3ac9c: 9 HARD, TODOS sobre
  # artefatos dele (a skill de design da marca dele; o nome dele na KB dele). Ele estava 0 HARD
  # antes do update, e os 9 travariam TODO commit seu — regressão entregue pelo próprio update.
  # `hub` NÃO é isento: um hub vendoriza para os projetos dele, e lá a regra continua valendo.
  # [[vendor-scrub-blind-spot]] · irmão do GAP3 (approx-count adopter-aware, dogfood de campo 2026-07-24).
  # (o crédito nominal do adotante fica no diário privado — esta guarda cobra isso, inclusive de mim)
  [ "${IS_LEAF}" -eq 1 ] && return 0
  # RAÍZES DERIVADAS DO TRANSPORTE, não redigidas. Medido 2026-09-13: esta lista tinha 9 raízes e o
  # `/meta:adopt` copiava 11 — `.claude/rules` e `.claude/workflows` VIAJAVAM e não eram varridos por
  # nome comercial de cliente. Guarda que varre menos do que o transporte emite é fail-open com cara de
  # cobertura. A SSOT é `.claude/utils/adopt/vendor-manifest.sh`; sem ela, FALHA FECHADA (lista vazia
  # reprovaria tudo, então a ausência é HARD nomeada, nunca silêncio).
  local _vm="${REPO_ROOT}/.claude/utils/adopt/vendor-manifest.sh" roots=()
  if [ -x "${_vm}" ] || [ -f "${_vm}" ]; then
    while IFS= read -r _r; do [ -n "${_r}" ] && roots+=("${_r}"); done < <(bash "${_vm}" --repo "${REPO_ROOT}" --emit-scrub-roots 2>/dev/null || true)
  fi
  if [ "${#roots[@]}" -eq 0 ]; then
    violation "HARD" ".claude/utils/adopt/vendor-manifest.sh" "REGRA 36 nao pode julgar: a SSOT do manifesto de vendorizacao nao respondeu (ausente ou vazia) — sem saber O QUE VIAJA, varrer e teatro. Restaure o script ou rode: bash .claude/utils/adopt/vendor-manifest.sh --emit-scrub-roots"
    return 0
  fi
  local targets=() r
  if [ -n "${ONLY_PATH}" ]; then
    local under=0
    for r in "${roots[@]}"; do case "${ONLY_PATH}" in "${REPO_ROOT}/${r}"/*) under=1 ;; esac; done
    [ "${under}" = "1" ] || return 0
    targets=("${ONLY_PATH}")
  else
    for r in "${roots[@]}"; do [ -e "${REPO_ROOT}/${r}" ] && targets+=("${REPO_ROOT}/${r}"); done
  fi
  [ ${#targets[@]} -gt 0 ] || return 0
  local terms term f
  # (1) nomes COMERCIAIS marcados (derivados, menos os marcadores que são vocabulário das guardas)
  terms="$(bash "${helper}" --emit-terms 2>/dev/null | grep -vE '^(CONFIDENCIAL|PRIVADO)$' || true)"
  # (1b) TERMOS DECLARADOS que o registro NÃO conhece — a rede que faltava debaixo de (1) e (2).
  # MEDIDO 2026-09-18, exposição PÚBLICA e ATIVA: as fixtures da guarda-irmã usavam nomes REAIS de
  # cliente como exemplo, em `.claude/validation/` — que viaja —, logo no repo público `onion-core`.
  # A guarda que impede nome de cliente de viajar CONTINHA nomes de cliente, e nada acusou: (1) e (2)
  # derivam do `members.yaml`, e nenhum daqueles clientes está registrado. É [[vendor-scrub-blind-spot]]
  # com dano consumado em vez de hipótese.
  # POR QUE UM ARQUIVO À PARTE, e não registrar no members.yaml: o `name:` de um membro é PROJETADO
  # para o console e o mapa públicos — registrar um cliente sob NDA ali trocaria um vazamento por
  # outro. Aqui o nome entra para ser PROCURADO, nunca exibido. E o arquivo vive em
  # `docs/evolution/`, que NÃO viaja: uma lista de nomes de cliente que viajasse seria o vazamento.
  # ⚠️ DESDE 2026-10-13 A LISTA MORA FORA DA ÁRVORE (o core ficou PÚBLICO, decisão do maestro): o
  # `client-terms.txt` versionado era, num repo público, o próprio vazamento — "não viaja no adopt" deixou
  # de bastar quando a própria árvore passou a ser vitrine. A fonte agora é a P8 do projection-safety.sh
  # (`ONION_CLIENT_TERMS_FILE` ou ~/.config/onion/client-terms.txt; no CI, o secret ONION_CLIENT_TERMS),
  # lida por `--emit-declared`. SEM a fonte: SOFT NAO-VERIFICADO nomeado (nunca verde mudo, nunca reprovar
  # tudo). E a lista que VOLTAR à árvore é HARD: é a regressão exata que esta mudança fecha.
  local _ct_legacy="${REPO_ROOT}/docs/evolution/federation/client-terms.txt" _decl="" _decl_rc=0
  if [ -z "${ONLY_PATH}" ] && [ -e "${_ct_legacy}" ]; then
    violation "HARD" "${_ct_legacy}" "[vendor-scrub/LISTA-NA-ARVORE] a lista de nomes privados voltou para a ÁRVORE do core, que é PÚBLICA — ela é o próprio vazamento. Mova o conteúdo para ONION_CLIENT_TERMS_FILE ou ~/.config/onion/client-terms.txt (0600) e tire o arquivo do índice"
  fi
  # P9 (2026-10-13, medido no update de um adotante hub): o default `~/.config/...` SÓ vale na FONTE. A
  # lista é a dos clientes DO CORE; lida em qualquer repo da máquina, acusou 6 HARD em arquivos PRÓPRIOS do
  # adotante (a KB das integrações dele, onde o parceiro dele é legítimo). Fora da fonte, sem lista explícita,
  # o helper devolve rc 4 e a varredura por nome privado não se aplica (o recorte é o da LISTA: os ids de
  # adotante abaixo continuam varridos). Lista EXPLÍCITA fora da fonte é ato deliberado: entra, e é DECLARADA.
  local _ct_state=""
  _ct_state="$(bash "${helper}" --ct-state 2>/dev/null || true)"
  if [ "${_ct_state}" = "explicit" ] && [ "$(_role)" != "source" ]; then
    violation "SOFT" "${REPO_ROOT}/docs/evolution/federation/members.yaml" "[vendor-scrub/LISTA-EXTERNA] papel '$(_role)': a varredura por nome privado está lendo uma lista EXTERNA passada explicitamente (ONION_CLIENT_TERMS_FILE ou --client-terms) — fora da fonte o default ~/.config/onion/client-terms.txt não vale (P9); acusação aqui é contra a lista que você escolheu passar"
  fi
  _decl="$(bash "${helper}" --emit-declared 2>/dev/null)" || _decl_rc=$?
  if [ "${_decl_rc}" -eq 4 ]; then
    :   # P9: papel sem default e sem lista explícita — a lista do core não é objeto deste repo
  elif [ "${_decl_rc}" -eq 3 ]; then
    violation "SOFT" "${REPO_ROOT}/docs/evolution/federation/members.yaml" "[vendor-scrub/NAO-VERIFICADO] fonte privada de termos AUSENTE (ONION_CLIENT_TERMS_FILE ou ~/.config/onion/client-terms.txt; no CI, o secret ONION_CLIENT_TERMS) — a superfície vendorizada NÃO foi varrida pelos nomes privados; só pelos ids de adotante"
  elif [ "${_decl_rc}" -ne 0 ]; then
    violation "SOFT" "${REPO_ROOT}/docs/evolution/federation/members.yaml" "[vendor-scrub/NAO-VERIFICADO] a fonte privada de termos não respondeu (rc=${_decl_rc}) — varredura por nome privado NÃO feita"
  else
    terms="${terms}
${_decl}"
  fi
  # (2) IDS de ADOTANTE — o id também identifica o cliente (um id pode ser nome de pessoa, ou mapear direto na marca).
  #     Derivados do members.yaml, EXCLUINDO os nomes do PRÓPRIO framework (onion-*) e do maestro (marcio*).
  #     Decisão do maestro 2026-07-22: a superfície portável não nomeia parceiros; o crédito nominal fica no
  #     diário privado (que não vendoriza).
  local members="${REPO_ROOT}/docs/evolution/federation/members.yaml"
  local ids=""
  # Exclui: nomes do próprio framework (onion-*), do maestro (marcio*), e da convenção de
  # FIXTURE (selftest-*) — senão a guarda deriva os membros-de-teste do members.yaml de um
  # sandbox e se acusa nas próprias fixtures (achado ao rodar: quebrou os testes do outbox-channel).
  # ALIASES (2026-11-27, D_ECOSYSTEM_NAMING_PATTERN_1127, SAC-567): o membro antigo fora do padrão de nomes ganha
  # `aliases: [..]` em vez de rename, e o alias é nome registrado como o id. Se a guarda lesse só o id, o alias seria
  # o ponto cego exato que esta regra existe para fechar. Mesmo filtro do id; a forma em fluxo numa linha só é
  # cobrada pelo members-validate.sh (REGRA 66), porque este leitor é awk.
  # CLASSE (2026-11-28, SAC-569): só o membro `class: client` (ou SEM classe: o default seguro) entra na varredura; o
  # `internal` (peça ou serviço do próprio Onion) tem nome público. A leitura é por membro, na linha de 4 espaços; o
  # members-validate.sh reprova quando a leitura deste awk diverge da do yaml.
  [ -r "${members}" ] && ids="$(awk 'function keep(v) { return (v !~ /^onion-/ && v !~ /^marcio/ && v !~ /^selftest-/ && length(v)>=4) }
    function flush(   i) { if (id != "" && cls != "internal") { if (keep(id)) print id; for (i=1;i<=na;i++) if (keep(al[i])) print al[i] } }
    /^[[:space:]]*-[[:space:]]*id:[[:space:]]/{flush(); v=$0; sub(/^[^:]*:[[:space:]]*/,"",v); sub(/[[:space:]]*#.*$/,"",v); gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); gsub(/["\047]/,"",v); id=v; cls=""; na=0; next}
    /^    class:[[:space:]]*/{ if (id != "" && cls == "") { v=$0; sub(/^    class:[[:space:]]*/,"",v); sub(/[[:space:]#].*$/,"",v); gsub(/["\047]/,"",v); cls=v }; next }
    /^[[:space:]]+aliases:[[:space:]]*\[/{v=$0; sub(/^[^\[]*\[/,"",v); sub(/\].*$/,"",v); n=split(v,A,","); for (i=1;i<=n;i++) { a=A[i]; gsub(/^[[:space:]"\047]+|[[:space:]"\047]+$/,"",a); if (a != "") al[++na]=a } }
    END { flush() }' "${members}" 2>/dev/null || true)"
  # '|| true': num adotante LIMPO (sem members.yaml nem nome comercial) terms+ids são vazios;
  # grep -v não casa nada → exit 1 → sob 'set -euo pipefail' abortaria o LINT INTEIRO. O core
  # nunca vê isso (sempre tem termos), mas todo adotante greenfield veria — achado ao rodar o
  # lint DENTRO da cópia de um adotante (a lição de campo: o core é o pior oráculo do que viaja).
  # Duas listas, porque o LOG do lint é público no CI de um repo público: o id de adotante é público
  # (P2) e pode ser impresso; o nome privado NUNCA — a mensagem diz só "nome da fonte privada".
  terms="$(printf '%s\n' "${terms}" | grep -v '^[[:space:]]*$' | sort -u || true)"
  ids="$(printf '%s\n' "${ids}" | grep -v '^[[:space:]]*$' | sort -u || true)"
  [ -n "${terms}${ids}" ] || return 0
  local _kind _list
  for _kind in private id; do
    if [ "${_kind}" = "private" ]; then _list="${terms}"; else _list="${ids}"; fi
    [ -n "${_list}" ] || continue
    while IFS= read -r term; do
      [ -n "${term}" ] || continue
      # termo privado que é também id público já é coberto pela volta dos ids (sem duplicar a violação)
      if [ "${_kind}" = "private" ] && grep -qxiF -- "${term}" <<< "${ids}"; then continue; fi
      while IFS= read -r f; do
        [ -n "${f}" ] || continue
        # Fixtures NÃO são exceção: um nome real de cliente num fixture VENDORIZA p/ todo adotante
        # igual a qualquer outro arquivo (achado 2026-07-22: um id de adotante num comentário de
        # crédito de fixture escapava a guarda e viajava). Os termos derivam de nomes REAIS — nenhum
        # fixture legítimo precisa deles (os de teste usam nomes inventados: acme-adopter, selftest-*).
        if [ "${_kind}" = "id" ]; then
          violation "HARD" "${f#${REPO_ROOT}/}" "[vendor-scrub] identificador de adotante '${term}' na superfície vendorizada — viaja p/ todo adotante (cross-tenant por adoção); generalize (o crédito nominal fica no diário privado)"
        else
          violation "HARD" "${f#${REPO_ROOT}/}" "[vendor-scrub] nome da fonte privada de termos na superfície vendorizada (o termo não é impresso: o log do CI é público) — viaja p/ todo adotante; generalize. Para achar: a lista sai do modo --emit-declared do projection-safety.sh; case-a com grep -nioF contra ${f#${REPO_ROOT}/}"
        fi
      # `-I`: arquivo BINÁRIO (NUL que o GNU grep vê antes do casamento) fica fora da busca por SUBSTRING.
      # MEDIDO 2026-10-27 (bancada da kg-ssot 4.31.0): um GIF de 837 KB vendorizado deu 1 HARD porque
      # um termo privado de 3 letras aparecia POR ACASO nos bytes comprimidos — com -i, cada posição
      # tem 8 grafias que casam, e a chance de colisão em ~800 mil posições é da ordem de 1. Acusação
      # que o texto não sustenta é ruído, e a guarda que grita sem motivo é a que se desliga.
      # Texto disfarçado de binário (SVG, JSON, HTML grande) NÃO tem NUL e continua coberto.
      # TETO DECLARADO: texto legível DENTRO de binário (metadado EXIF/XMP, PDF sem compressão, .tar
      # sem compressão, sqlite), texto com um NUL perdido e arquivo esparso não são vistos aqui — pede um
      # passo PRÓPRIO de extração por formato, não substring em bytes crus. E o -I não é absoluto:
      # binário SEM NUL, ou com o 1º NUL depois de MBs, ainda casa (passada adversarial, 2026-10-27).
      done < <(grep -rilIF -- "${term}" "${targets[@]}" 2>/dev/null | sort -u)
    done <<< "${_list}"
  done

}

# ===========================================================================
# Segunda metade da REGRA 36 (Superfície VENDORIZADA sem nome comercial de cliente): por FORMA,
# porque a primeira falha pelo VOCABULÁRIO.
# (o cabeçalho NÃO usa a forma `# REGRA <n> — <título>`: esse é o padrão que o rules-registry.sh
#  lê como DECLARAÇÃO de regra, e um segundo `# REGRA 36 —` faz o gerador abortar por duplicata)
#
# A derivação do `members.yaml` está certa (nome hardcoded num script é o próprio vazamento), mas
# cliente NÃO REGISTRADO é invisível para ela. Medido 2026-09-14: o nome de um cliente de PoC
# viajava em DOIS arquivos e a guarda nunca cobrou. Classe [[guarda-por-lista-falha-pelo-vocabulario]].
#
# ⚠️ POR QUE ESTA METADE É FUNÇÃO SEPARADA, e não um bloco no fim da irmã (defeito MEDIDO na
# passada adversarial de 2026-09-14, e é a ironia exata da tese): escrita DENTRO de
# `check_vendored_surface_clean`, ela ficava atrás de DOIS `return 0` que não são dela —
#   · `[ "${IS_LEAF}" -eq 1 ] && return 0` — a isenção de adotante-folha existe por CIRCULARIDADE
#     (no adotante o `members.yaml` é o vendorizado do core, então a derivação acusava o dono do
#     próprio nome). A forma NÃO tem essa circularidade, e morria junto: em `role: adopted` — o
#     destino da MAIORIA — o detector era código morto. Provado por mutante: nome de cliente
#     injetado passa em `adopted` e é pego em `hub`.
#   · `[ -n "${terms}" ] || return 0` — pior ainda: a guarda que existe PORQUE a lista não vê o
#     não-registrado só rodava SE a lista produzisse vocabulário. Com `members.yaml` enxuto (um
#     hub, um fork do core), `grep -c vendor-scrub/FORMA` dava 0 enquanto o detector, chamado
#     direto no mesmo sandbox, achava os dois vazamentos. Em silêncio.
# A cura é estrutural, não um `if` a mais: quem não compartilha a precondição não compartilha a
# função. Esta roda para TODO papel e sem depender de registro nenhum.
# ===========================================================================
check_vendored_surface_form() {
  local _form="${SCRIPT_DIR}/vendor-scrub-form-check.sh" _fbase="${SCRIPT_DIR}/vendor-scrub-form-baseline.txt"
  [ -f "${_form}" ] || return 0
  # REGRA DE REPO, NÃO DE ARQUIVO — sai cedo sob `--only`. O detector varre a superfície INTEIRA
  # (é o ponto: candidato novo em qualquer lugar dela), então sob escopo de arquivo ele reportaria
  # violação de arquivo ALHEIO e quebraria o contrato do `--only`. Mesmo padrão das irmãs de repo.
  [ -n "${ONLY_PATH:-}" ] && return 0
  local _fnow _fprev _fnew
  _fnow="$(bash "${_form}" "${REPO_ROOT}" 2>/dev/null || true)"
  _fprev="$(grep -v '^#' "${_fbase}" 2>/dev/null | grep -v '^[[:space:]]*$' || true)"
  _fnew="$(comm -23 <(printf '%s\n' "${_fnow}" | grep -v '^[[:space:]]*$' | sort -u) \
                    <(printf '%s\n' "${_fprev}" | sort -u) || true)"
  [ -n "${_fnew//[[:space:]]/}" ] || return 0
  while IFS='|' read -r _ff _ft; do
    [ -n "${_ff}" ] || continue
    violation "HARD" "${_ff}" "[vendor-scrub/FORMA] candidato a nome comercial '${_ft}' NOVO na superfície vendorizada — a derivação do members.yaml não o vê (cliente não registrado é invisível). Se for cliente REAL, remova do texto; se for legítimo (sigla, nome fictício, citação), regenere: bash .claude/validation/vendor-scrub-form-check.sh --emit-baseline > .claude/validation/vendor-scrub-form-baseline.txt"
  done <<< "${_fnew}"
}

# ===========================================================================
# REGRA 23 — Frontmatter: category: em agentes (a metade 'model: em comandos' foi REVOGADA pela REGRA 71) [HARD]
# previne: agente sem category: — o roteamento/inventário dependem dele. Até 2026-09-03 esta regra também EXIGIA
#   model: em comandos; a REGRA 71 inverteu (comando segue a escada da sessão; tiering é dos agentes) — Aufhebung:
#   o número fica, a metade de comando sai, e a fixture r23 bad-command-no-model virou caso BOM.
#   Origem: Q_LINT_FRONTMATTER do KG (achados D8-20/D8-21 da auditoria
#   2026-07-04 — o gap deixou 7 artefatos divergirem em silêncio; a regra
#   impede o 8º). Escopo DELIBERADAMENTE determinístico: granularidade de
#   allowed-tools ficou DE FORA — é julgamento (o Bash(bash *) do adopt provou
#   que escopo largo às vezes é uso real; regra heurística geraria FP).
#   Mesmo molde/exclusões da R1 (agentes) e R2 (comandos: sem common/, sem README).
# ===========================================================================
check_frontmatter_model_category() {
  while IFS= read -r -d '' agent; do
    if ! grep -q "^category:" "${agent}"; then
      violation "HARD" "${agent}" "frontmatter de agente sem category: — exigido pelo inventário/roteamento (achado D8-21, auditoria 2026-07-04) — adicione 'category: <categoria>' ao frontmatter (ex.: o nome do subdiretório em .claude/agents/)"
    fi
  done < <(_find "${CLAUDE_DIR}/agents" -name "*.md" ! -iname 'readme.md' -print0 2>/dev/null)
}

# ===========================================================================
# REGRA 27 — Dependência de script de comando empacotado [HARD]
# previne: comando empacotado dependendo de script ausente no bundle
#   Todo script .claude/validation/*.sh que um comando EMPACOTADO (num manifesto de
#   vertical/work-tools) declara em `allowed-tools:` deve estar no VALIDATION[] do MESMO
#   manifesto — OU ser um script de HARNESS sempre-presente num repo adotado (allowlist).
#   Senão o plugin/bundle herda um DEAD-REF (o comando invoca um script ausente). Nasceu do
#   sinal de campo kg-radar 2026-07-19: engineer:work.md cabeava kg-radar.sh com VALIDATION=()
#   vazio → todo standalone montado herdava referência morta. Roda no source (o adotante não monta).
# ===========================================================================
check_bundled_command_script_deps() {
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  # GATE POR RELEVÂNCIA sob --only — ver o racional em check_role_bundle_sync (mesmo Elenxo).
  # Área inclui commands/ e validation/: o manifesto declara scripts que os comandos citam.
  if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in */utils/marketplace/*|*/commands/*|*/validation/*.sh) : ;; *) return 0 ;; esac; fi
  local vdir="${SCRIPT_DIR}/../utils/marketplace/verticals"
  [ -d "${vdir}" ] || return 0
  # Harness sempre-presente num repo adotado (não precisa estar no VALIDATION[] do bundle).
  local harness=" onion-version.sh inventory.sh resolve-integration-branch.sh pin-integrity-check.sh lint-artifacts.sh lint-selftest.sh session-beacon.sh "
  local man
  for man in "${vdir}"/*.manifest.sh; do
    [ -f "${man}" ] || continue
    local dump pname="" valset=" ${harness}"; local -a cmds=()
    dump="$( COMMANDS=(); VALIDATION=(); PLUGIN_NAME=""; . "${man}" 2>/dev/null
             printf 'N\t%s\n' "${PLUGIN_NAME}"
             for c in "${COMMANDS[@]}"; do printf 'C\t%s\n' "${c}"; done
             for v in "${VALIDATION[@]}"; do printf 'V\t%s\n' "$(basename "${v}")"; done )"
    local k val
    while IFS=$'\t' read -r k val; do
      case "${k}" in N) pname="${val}";; C) cmds+=("${val}");; V) valset+="${val} ";; esac
    done <<< "${dump}"
    local c files f s
    for c in "${cmds[@]}"; do
      if [ -d "${REPO_ROOT}/${c}" ]; then files="$(find "${REPO_ROOT}/${c}" -maxdepth 1 -name '*.md' 2>/dev/null)"; else files="${REPO_ROOT}/${c}"; fi
      for f in ${files}; do
        [ -f "${f}" ] || continue
        for s in $(grep -m1 '^allowed-tools:' "${f}" 2>/dev/null | grep -oE '\.claude/validation/[a-z0-9-]+\.sh' | sed 's#.*/##' | sort -u); do
          case "${valset}" in
            *" ${s} "*) : ;;
            *) violation "HARD" "utils/marketplace/verticals/$(basename "${man}")" "comando '$(basename "${f}")' declara .claude/validation/${s} em allowed-tools, mas o manifesto '${pname}' não o inclui em VALIDATION[] (nem é harness) — dead-ref no bundle" ;;
          esac
        done
      done
    done
  done
}

# ===========================================================================
# REGRA 39 — Registro de REGRAS derivado e em paridade com as guardas [HARD]
# previne: lint-rules.md driftando das guardas (nº duplicado ou regra órfã)
#           GERADO por rules-registry.sh (parseia os docstrings '# REGRA N — …' e o corpo de cada
#           guarda p/ severidade). É o "documento de conhecimento da rede": vendorizado em
#           .claude/validation/lint-rules.md, viaja no /meta:adopt. O gerador FALHA se houver
#           número duplicado ou regra sem categoria — a catraca contra colisão e contra regra órfã.
# ===========================================================================
check_rules_registry_sync() {
  local gen="${SCRIPT_DIR}/rules-registry.sh"
  local doc="${SCRIPT_DIR}/lint-rules.md"
  [ -f "${gen}" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  # Honra --only: só roda se o alvo for o gerador, o doc, ou o próprio lint (a fonte dos docstrings).
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${gen}"|"${doc}"|"${SCRIPT_DIR}/lint-artifacts.sh") : ;; *) return 0 ;; esac
  fi
  local tmp; tmp="$(mktemp)"
  if ! bash "${gen}" > "${tmp}" 2>/dev/null; then
    violation "HARD" ".claude/validation/lint-rules.md" "gerador do registro FALHOU (número de REGRA duplicado ou regra sem categoria) — rode: bash .claude/validation/rules-registry.sh"
    rm -f "${tmp}"; return
  fi
  if [ ! -f "${doc}" ]; then
    violation "HARD" ".claude/validation/lint-rules.md" "registro ausente — rode: bash .claude/validation/rules-registry.sh > .claude/validation/lint-rules.md"
    rm -f "${tmp}"; return
  fi
  if ! diff -q "${doc}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" ".claude/validation/lint-rules.md" "$(_drift_tag)registro desatualizado vs docstrings — regenere: bash .claude/validation/rules-registry.sh > .claude/validation/lint-rules.md"
  fi
  rm -f "${tmp}"
}

# ===========================================================================
# REGRA 40 — Adotante: .onion-version DEVE estar trackeado no git [HARD]
# previne: adotante com .onion-version não-trackeado — 156 falso-HARD
#           Achado de campo 2026-07-22: o stamp é GITIGNORED na fonte (lá a identidade é lida ao vivo,
#           backstop local). Numa cópia gerada à mão (git add -A respeita o ignore) o stamp NÃO era
#           commitado → o clone perdia o marcador `role: adopted` → o role-guard de _scan_relative_links
#           e os guards de plugins tratavam o clone como role: source → links/plugins core-only viravam
#           156 falso-HARD. O adopt CANÔNICO force-adda; esta guarda garante que qualquer adotante
#           (à mão ou não) commite o stamp. Dispara p/ role: adopted OU hub (ambos são stamps de
#           adoção), em repo git. Fecha o buraco no mecanismo (não one-off): [[fix-must-become-mechanism]].
# ===========================================================================
# REGRA 46 — Canal da federação: diretório de outbox tem membro correspondente [SOFT]
# previne: anúncio órfão — diretório de outbox cujo nome não é id de membro nunca é servido pelo pull, e some em silêncio
# ------------------------------------------------------------------------------------
# Enquanto a entrega downstream era `cp` guiado por --target, o NOME do diretório de
# outbox nunca importou: o carteiro sabia o caminho. Com o pull (ADR transport-pull), o
# nome VIRA A CHAVE — o endpoint serve `outbox/<member-id>/_processed/` e resolve o
# membro pela organização do token. Diretório que não corresponde a membro é anúncio que
# NUNCA será servido, e some em silêncio.
#
# Achado de campo 2026-07-28: uma correção de id de membro (tirar o nome de uma empresa
# da superfície pública) renomeou o membro e deixou o diretório de outbox antigo para
# trás. 25 anúncios ficaram órfãos por 19 dias, e só apareceram quando o pull tornou a
# convenção executável. Esta guarda os teria pego no mesmo dia da renomeação.
check_federation_outbox_membership() {
  local base="docs/evolution/federation/outbox" members="docs/evolution/federation/members.yaml"
  [ -d "${REPO_ROOT}/${base}" ] && [ -f "${REPO_ROOT}/${members}" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0   # sem python3, não fingir que passou
  local orfaos
  orfaos="$(cd "${REPO_ROOT}" && python3 - "${members}" "${base}" <<'PYEOF'
import sys, os, re
members, base = sys.argv[1], sys.argv[2]
# leitura tolerante: `  - id: <slug>` no topo de cada membro (sem exigir pyyaml)
ids = set(re.findall(r'^\s*-\s+id:\s*([A-Za-z0-9._-]+)\s*$', open(members, encoding='utf-8').read(), re.M))
for d in sorted(os.listdir(base)):
    # `_`-prefixado e convenção de área reservada (como `_processed`, `_archive`):
    # não é canal de membro e portanto não pede membro correspondente.
    if d.startswith('_') or not os.path.isdir(os.path.join(base, d)) or d in ids:
        continue
    n = 0
    for root, _, files in os.walk(os.path.join(base, d)):
        n += sum(1 for f in files if f.endswith('.md') and f.lower() != 'readme.md')
    print(f"{d}\t{n}")
PYEOF
)"
  [ -n "${orfaos}" ] || return 0
  local d n
  while IFS=$'\t' read -r d n; do
    [ -n "${d}" ] || continue
    # SOFT, nunca HARD — e a escolha NAO e minha: o selftest da REGRA 28 (caso 7) defende
    # essa propriedade desde 2026-07-19, porque anuncio orfao PRE-EXISTENTE bloquearia o CI
    # de qualquer adotante que ja tenha um. Eu tinha escrito HARD sem saber, e o selftest
    # reprovou — que e exatamente para isso que ele existe.
    violation "SOFT" "${base}/${d}" "[federação/outbox-órfã] diretório sem membro correspondente em members.yaml — ${n} anúncio(s) que o pull NUNCA servirá (o endpoint resolve por member-id). Renomeie o diretório para o id do membro, ou registre o membro"
  done <<< "${orfaos}"
}

# REGRA 47 — Narração do KG cita ids que existem no grafo [HARD]
# previne: narração que cita nó inexistente no grafo — console embute e DROPA ids mortos silenciosamente
# ------------------------------------------------------------------------------------
# A narração pré-cozida é o único ponto com LLM do console (kg-console.sh a embute opt-in).
# A doutrina KG-SSOT manda "citar ids de nó, nunca re-derivar da prosa"; sem mecanismo isso
# é promessa. Esta guarda a torna determinística: todo <slug>.narration.json COMMITADO tem de
# validar contra seu .kg.yaml irmão (via kg-narrate-validate.sh) — todo id do tour/resumos
# existe no grafo. Senão o console dropa o id morto sem avisar (o no-op silencioso de sempre).
# Pula gracioso sem python3 (o validador degrada a exit 3). [[fix-must-become-mechanism]]
check_kg_narration_valid() {
  local validator="${REPO_ROOT}/.claude/validation/kg-narrate-validate.sh"
  [ -f "${validator}" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0   # sem python3 o validador degrada — não fingir que passou
  local narr rel kg rc out
  while IFS= read -r narr; do
    [ -n "${narr}" ] || continue
    rel="${narr#${REPO_ROOT}/}"
    # ONLY_PATH é ABSOLUTO (normalizado no topo do arquivo); comparar com `rel` NUNCA casava,
    # e a regra dava `continue` em toda narração — no-op SILENCIOSO exatamente no modo `--only`,
    # que é o do pre-commit e o do selftest. Uma fixture de R47 passaria como "good" para sempre.
    # Na rodada completa a guarda funcionava, então o furo era invisível. Achado 2026-08-03.
    # [[fix-must-become-mechanism]] As irmãs (R29 etc.) já comparavam absoluto — este era o ímpar.
    if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in "${narr}") : ;; *) continue ;; esac; fi
    kg="${narr%.narration.json}.kg.yaml"
    if [ ! -f "${kg}" ]; then
      violation "HARD" "${rel}" "[kg/narração] narração sem .kg.yaml irmão ($(basename "${kg}")) — narração órfã não projeta grafo nenhum"
      continue
    fi
    rc=0; out="$(bash "${validator}" "${kg}" 2>&1)" || rc=$?
    if [ "${rc}" -eq 1 ]; then
      violation "HARD" "${rel}" "[kg/narração] INVÁLIDA — cita id que o grafo não tem (o console o dropa em silêncio). Detalhe: $(printf '%s' "${out}" | tr '\n' ' ' | sed 's/  */ /g')"
    fi
  done < <(find "${REPO_ROOT}" -type f -name '*.narration.json' -path '*/graph/*' 2>/dev/null)
}

check_onion_version_tracked() {
  local stamp="${REPO_ROOT}/.claude/.onion-version"
  [ -f "${stamp}" ] || return 0
  # ⚠️ LE O PORTEIRO, NAO RE-DERIVA: esta linha era a SEGUNDA FORMA do mesmo predicado, sem o
  # `_ROLE_TAIL` — exatamente o rombo que o comentario de :84-92 declara ter fechado ("um predicado,
  # um lugar"). Com `role: standaloneX` num stamp editado a mao, ela casava por prefixo e o
  # `IS_DERIVED` nao. Reusar a variavel mata a divergencia e faz a bancada de vocabulario cobrir os
  # dois de uma vez. Achado da passada adversarial deste PR.
  [ "${IS_DERIVED}" -eq 1 ] || return 0   # adotante, hub OU fonte-desacoplada (todos carregam stamp que o clone precisa trackear)
  git -C "${REPO_ROOT}" rev-parse --git-dir >/dev/null 2>&1 || return 0     # precisa ser repo git
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${stamp}") : ;; *) return 0 ;; esac
  fi
  if ! git -C "${REPO_ROOT}" ls-files --error-unmatch .claude/.onion-version >/dev/null 2>&1; then
    violation "HARD" ".claude/.onion-version" "repo derivado (role: adopted|hub, ou fonte-desacoplada com decoupled_from) com .onion-version NÃO trackeado — commite-o ('git add -f .claude/.onion-version'): senão o clone perde o marcador e TODOS os guards de adotante desligam (links/plugins core-only viram falso-HARD em massa no clone). Achado 2026-07-22."
  fi
}

# ===========================================================================
# REGRA 41 — Topologia da família: SSOT no KG com procedimentos EXISTENTES [HARD]
# previne: SSOT de topologia da família apontando a procedimentos inexistentes
#           A topologia (docs/onion/graph/onion-family-topology-2026-07.kg.yaml) é a fonte que as faces de
#           CONDUÇÃO projetam (wizard/onboarding/scaffold — onion-guided-lifecycle.md). Se o SSOT mentir,
#           os fluxos de ajuda dessincronizam do que os comandos fazem — o medo do maestro. Esta guarda o
#           impede: (a) toda TRANSIÇÃO ativa (TX_*, status: confirmed) traceia um procedimento que EXISTE no filesystem;
#           (b) todo PAPEL ativo (ROLE_*, status: confirmed) existe em roles.yaml. Gated (status: open) é
#           pulado. Molde de check_role_bundle_sync. Pula gracioso sem python+yaml. [[fix-must-become-mechanism]]
# ===========================================================================
check_family_topology_sync() {
  local kg="${REPO_ROOT}/docs/onion/graph/onion-family-topology-2026-07.kg.yaml"
  local roles="${REPO_ROOT}/.claude/utils/marketplace/roles.yaml"
  [ -f "${kg}" ] || return 0
  have_py_yaml || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${kg}"|"${roles}") : ;; *) return 0 ;; esac
  fi
  local out
  out="$(python3 - "${kg}" "${roles}" "${REPO_ROOT}" <<'PY'
import sys, yaml, os, re
kg, roles_path, root = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    d = yaml.safe_load(open(kg, encoding='utf-8')) or {}
except Exception as e:
    print("ERRO\tKG ilegível: %s" % e); sys.exit(0)
# papéis reais de roles.yaml (chaves sob 'roles:')
real_roles = set()
try:
    r = yaml.safe_load(open(roles_path, encoding='utf-8')) or {}
    real_roles = set((r.get('roles') or {}).keys())
except Exception:
    pass
for n in (d.get('nodes') or []):
    nid = n.get('id', ''); status = n.get('status', '')
    if status != 'confirmed':
        continue  # gated (open) é pulado — transição/papel futuro, sem procedimento ainda
    if nid.startswith('TX_'):
        tr = n.get('trace', '')
        if not tr:
            print("SEM-TRACE\t%s: transição ativa sem trace: (aponte ao procedimento que a implementa)" % nid)
        elif not os.path.exists(os.path.join(root, tr)):
            print("TRACE-MORTO\t%s: trace '%s' não resolve — procedimento ausente (o SSOT mentiria p/ o wizard)" % (nid, tr))
    elif nid.startswith('ROLE_'):
        role = nid[len('ROLE_'):]
        # decoupled_source é VARIANTE de source (stamp: role: source + decoupled_from), não um bundle-role
        # próprio — sua superfície é a do source. Não exigir chave em roles.yaml.
        if role == 'decoupled_source':
            continue
        if real_roles and role not in real_roles:
            print("PAPEL-ORFAO\t%s: papel '%s' não existe em roles.yaml (SSOT da topologia divergente do bundle)" % (nid, role))
PY
)" || true
  if [ -n "${out}" ]; then
    while IFS=$'\t' read -r tag msg; do
      [ -n "${msg}" ] || continue
      violation "HARD" "docs/onion/graph/onion-family-topology-2026-07.kg.yaml" "[topologia/${tag}] ${msg} — edite o node no .kg.yaml: preencha/corrija 'trace:' apontando a um procedimento existente, ou alinhe o papel a uma chave real de roles.yaml"
    done <<< "${out}"
  fi
}

# ===========================================================================
# REGRA 48 — Referência de caminho `.claude/…` em backtick (prosa) que não resolve [HARD]
# previne: referência .claude/ em backtick na prosa apontando p/ arquivo inexistente (ponteiro morto silencioso)
#   Origem: dogfood de campo 2026-07-30 — `.claude/utils/clickup-formatting.md` era citado em
#   CLAUDE.md, integrations.md e no agente @onion, mas o arquivo NÃO existe (o fragmento real é
#   common:prompts:clickup-patterns). A REGRA 22 só pega LINKS markdown [x](path) em docs/evolution|
#   knowledge-base; referência de caminho em BACKTICK na prosa da constituição/meta-specs/agentes/
#   comandos ficava sem guarda determinística — só revisor semântico a pegaria. Esta a fecha.
#   Escopo do ALVO: SÓ `.claude/…ext` (presente em todo repo com o framework → sem o falso-HARD de
#   adotante que a REGRA 22 precisa contornar p/ docs core-only). Filtros contra falso-positivo
#   (dogfood do desenho: 143 refs reais no core → 0 broken, 0 FP):
#   - IGNORA code fences ``` (o path pode ser do arquivo GERADO, não deste — lição da REGRA 22);
#   - IGNORA alvo NÃO-kebab (`MyAgent.md`/`X.md`/`misc/MyCommand.md` são EXEMPLOS; arquivo .claude/
#     real é kebab-case por REGRA 6) — basenames all-caps convencionais (SKILL/README/…) exentos;
#   - IGNORA placeholders/globs (`<>[]{}*$ ` e `...`) e paths sem extensão de arquivo (ref de diretório);
#   - ALLOWLIST de alvos OPCIONAIS documentados (resolvidos-se-existirem): `.claude/onion-context.yaml`
#     (override de contexto do consumidor, resolvido pelos resolvers das skills *-context).
#   Role-guard (espelha REGRA 22): num door role-scoped a meta-factory + verticais não-base são selados
#   (ausentes-por-desenho) — pular SÓ o alvo-ausente nesses prefixos quando adopted/hub. Sem jq. [[fix-must-become-mechanism]]
# ===========================================================================
# Lista de arquivos da superfície de framework (honra --only via _find; CLAUDE.md tratado à parte
# por viver na raiz, fora das raízes de _find). Poda de worktrees vem de graça no _find.
_backtick_ref_files() {
  if [ -z "${ONLY_PATH}" ] || [ "${ONLY_PATH}" = "${REPO_ROOT}/CLAUDE.md" ]; then
    [ -f "${REPO_ROOT}/CLAUDE.md" ] && printf '%s\0' "${REPO_ROOT}/CLAUDE.md"
  fi
  # Isenta fixtures (convenção do topo deste arquivo, ~L67): a regra varre `.claude/**`,
  # e é ali que as fixtures VIVEM — uma fixture `bad` com ponteiro morto DELIBERADO
  # dispararia a guarda real e o repo reprovaria por ter teste.
  # Furo PRÉ-EXISTENTE, latente desde que a R48 nasceu (2026-07-30) e invisível porque
  # ela não tinha fixture nenhuma; apareceu no minuto em que a primeira foi criada.
  _find "${CLAUDE_DIR}" -name '*.md' ! -path '*/validation/fixtures/*' -print0 2>/dev/null
  _find "${REPO_ROOT}/docs/meta-specs" -name '*.md' -print0 2>/dev/null
}

check_backtick_path_refs() {
  local adopted=""
  [ "${IS_DERIVED}" -eq 1 ] && adopted=1
  local f lineno tok
  while IFS= read -r -d '' f; do
    [ -f "${f}" ] || continue
    while IFS=$'\t' read -r lineno tok; do
      [ -n "${tok}" ] || continue
      # allowlist: alvos OPCIONAIS documentados (override do consumidor, resolvido-se-existir)
      case "${tok}" in
        .claude/onion-context.yaml) continue ;;
      esac
      [ -e "${REPO_ROOT}/${tok}" ] && continue
      if [ -n "${adopted}" ]; then
        # door role-scoped: meta-factory + verticais não-base selados (ausentes-por-desenho)
        case "${tok}" in
          .claude/commands/meta/*|.claude/commands/design/*|.claude/commands/development/*|.claude/commands/quick/*) continue ;;
          .claude/agents/meta/*|.claude/agents/compliance/*|.claude/agents/research/*) continue ;;
          .claude/validation/lint-selftest.sh|.claude/validation/federation-*|.claude/validation/kg-*|.claude/validation/graph.sh|.claude/validation/constellation-map.sh|.claude/validation/diary-index.sh|.claude/validation/a2a-*|.claude/validation/trust-topology-check.sh|.claude/validation/lint-design-tokens.sh) continue ;;
        esac
      fi
      violation "HARD" "${f}" "referência de caminho em backtick (linha ${lineno}): \`${tok}\` não resolve — ponteiro morto (arquivo movido/renomeado? cite o fragmento/caminho real)"
    done < <(awk '
      /^[[:space:]]*```/ { fence = !fence; next }
      fence { next }
      {
        line = $0
        while (match(line, /`[^`]+`/)) {
          tok = substr(line, RSTART + 1, RLENGTH - 2)
          line = substr(line, RSTART + RLENGTH)
          if (tok !~ /^\.claude\//) continue
          if (tok !~ /\.(md|sh|json|ya?ml|html|txt)$/) continue
          if (tok ~ /[<>\[\]{}*$ ]/) continue
          if (tok ~ /\.\.\./) continue
          # gate kebab-case: arquivo .claude/ real é kebab (REGRA 6). Remove basenames all-caps
          # convencionais; se sobrou maiúscula → EXEMPLO (MyAgent/X), não referência real → pula.
          probe = tok
          gsub(/\/(SKILL|README|CLAUDE|MEMORY|INDEX|CHANGELOG|LICENSE)\.[a-z]+$/, "/", probe)
          if (probe ~ /[A-Z]/) continue
          printf "%d\t%s\n", NR, tok
        }
      }
    ' "${f}")
  done < <(_backtick_ref_files)
}

# ===========================================================================
# REGRAS LENTAS EM PARALELO (KG-vps-432, 2026-12-23)
# ===========================================================================
# As regras de _PAR_RULES rodam antes da hora, em poucos trabalhadores de fundo. A CHAMADA de cada uma continua onde
# sempre esteve (`check_x` no nível do script): ali o pai espera o resultado, imprime a saída e soma as contagens. Por
# isso a ordem, o sumário, o ONION_LINT_HARD_FILE e o código de saída são os da série.
#   POR QUE POR REGRA, e não por grafo dentro da regra: as lentas são juízes diferentes (bash, awk, python), cada um
#   com o próprio laço e agregado do corpus (paridade, baseline, projeção); fatiar por grafo mexeria no veredito de
#   cada um. Aqui nenhum juiz muda.
#   ENTRA NA LISTA a regra que só lê o repo, só escreve em mktemp e não grava variável que outra regra leia. O que ela
#   muda no shell e o pai precisa é só o que _par_run_rule devolve: as três contagens e os «não se aplica».
#   NUNCA VERDE SEM MEDIR: trabalhador morto, regra que sai sem estado, linha VIOLATION perdida ou espera estourada
#   derrubam o lint pelo caminho da morte (rc 2, «NAO PUDE JULGAR»). Regra que nenhum trabalhador pegou roda no pai.
#   ONION_LINT_JOBS=N: processos do lint ao mesmo tempo, com o pai (1 = série). Sem ela: até 4, limitado pelas CPUs e
#   pela carga da máquina. ONION_LINT_JOB_TIMEOUT_S: teto da espera por UMA regra (padrão 1800 s).
# Da mais cara para a mais barata (medido em 2026-12-23): a fila é consumida nesta ordem.
_PAR_RULES=(
  check_generated_projection_sync check_kg_view_sync check_kg_census_parity check_inventory_total_drift
  check_kg_born_marker check_kg_radar_integrity check_evolution_links check_kg_machine_path check_kg_yaml_validity
  check_kg_verification_coverage check_identifier_language check_kg_projection check_vendored_surface_clean
  check_kg_trace_resolve check_kg_read_index_sync check_kb_vendored_links check_kg_backlog check_projection_safety
)
_PAR_DIR=""; _PAR_PIDS=()
declare -A _PAR_DEF=() _PAR_BOUND=()

_par_jobs() {  # → quantos processos usar (1 = série)
  local want="${ONION_LINT_JOBS:-}" cpus load
  if [ -n "${want}" ]; then
    if [[ "${want}" =~ ^[1-9][0-9]?$ ]]; then printf '%s' "${want}"
    else echo "ONION_LINT_JOBS='${want}' inválido (1 a 99) — sigo em série" >&2; printf 1; fi
    return 0
  fi
  want=4
  cpus="$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)"
  [[ "${cpus}" =~ ^[1-9][0-9]*$ ]] || { printf 1; return 0; }
  [ "${cpus}" -ge "${want}" ] || want="${cpus}"
  # carga (1 min) por CPU: >= 1 tira um, >= 1,5 deixa dois, >= 2 volta à série. Sem /proc/loadavg só as CPUs limitam.
  if [ -r /proc/loadavg ]; then
    read -r load _ < /proc/loadavg; load="${load%%.*}"
    if   [ "${load}" -ge $(( cpus * 2 )) ]; then want=1
    elif [ $(( load * 2 )) -ge $(( cpus * 3 )) ] && [ "${want}" -gt 2 ]; then want=2
    elif [ "${load}" -ge "${cpus}" ] && [ "${want}" -gt 3 ]; then want=3; fi
  fi
  printf '%s' "${want}"
}

_par_run_rule() {  # $1=regra — roda num subshell com `set -e`, como no nível do script; o estado só nasce se ela chega ao fim
  local r="$1" base="${_PAR_DIR}/$1" n na=""
  HARD_COUNT=0; SOFT_COUNT=0; TOTAL_COUNT=0; NA_COUNT=0; NA_RULES=""; RULE_NA_SEEN=()
  if [ -n "${ONION_LINT_HARD_FILE:-}" ]; then ONION_LINT_HARD_FILE="${base}.hard"; : > "${base}.hard"; fi
  "${r}"
  for n in "${!RULE_NA_SEEN[@]}"; do na="${na} ${n}"; done
  printf '%s %s %s%s\n' "${HARD_COUNT}" "${SOFT_COUNT}" "${TOTAL_COUNT}" "${na}" > "${base}.state"
}

_par_worker() {  # $1=número do trabalhador — líder do próprio grupo de processos (ver _par_start)
  trap - EXIT; set +e +m
  local r rc t0 t1 base
  # o pai pode sumir por SIGKILL, sem trap: o vigia derruba o grupo inteiro
  ( while kill -0 "$$" 2>/dev/null; do sleep 2; done; kill -KILL -- "-$2" ) >/dev/null 2>&1 &
  for r in "${_PAR_RULES[@]}"; do
    [ -n "${_PAR_DEF[${r}]:-}" ] || continue
    ln -s "$1" "${_PAR_DIR}/${r}.claim" 2>/dev/null || continue     # atômico: um dono por regra
    base="${_PAR_DIR}/${r}"; t0="${EPOCHREALTIME:-0}"
    if [ "${_PAR_MERGED}" -eq 1 ]; then ( set -e; _par_run_rule "${r}" ) > "${base}.out" 2>&1
    else ( set -e; _par_run_rule "${r}" ) > "${base}.out" 2> "${base}.err"; fi
    rc=$?; t1="${EPOCHREALTIME:-0}"
    printf '%s %s\n' "${rc}" "$(( ${t1/[.,]/} - ${t0/[.,]/} ))" > "${base}.tmp" && mv "${base}.tmp" "${base}.done" || exit 1
  done
  exit 0
}

_par_start() {
  local jobs r k def sig=""
  [ -z "${ONLY_PATH}" ] || return 0        # --only julga um arquivo: a rodada já é curta
  jobs="$(_par_jobs)"; [ "${jobs}" -gt 1 ] || return 0
  _PAR_DIR="$(mktemp -d)" || { _PAR_DIR=""; return 0; }
  # sem trap, o Ctrl-C que chega durante um filho que o trata não encerra o bash, e os trabalhadores seguem (medido)
  trap 'exit 130' INT
  # a definição que está mais abaixo no arquivo ainda não foi lida: extrai do próprio fonte. O _par_bind só usa o
  # resultado se ela for IDÊNTICA à que o bash leu depois; se não for, a regra roda em série.
  for r in "${_PAR_RULES[@]}"; do
    if ! declare -F "${r}" >/dev/null; then
      def="$(sed -n "/^${r}() {\$/,/^}\$/p" "${BASH_SOURCE[0]}")"
      { [ -n "${def}" ] && eval "${def}"; } 2>/dev/null || continue
    fi
    _PAR_DEF["${r}"]="$(declare -f "${r}")"
  done
  [ "${RULE_MAP_BUILT}" = 1 ] || _rule_map_build
  _PAR_MERGED=0; if [ /dev/stdout -ef /dev/stderr ]; then _PAR_MERGED=1; fi   # `2>&1` do chamador: mantém o intercalado
  # sinal entre criar o trabalhador e guardar o PID deixava um trabalhador que o _par_stop não conhece, gravando na pasta
  # que o rm apaga (achado ao investigar o SAC-1643, cuja falha original não reproduziu): o trap só marca, e o sinal volta a valer depois do registro, com a mesma saída de antes
  trap 'sig=INT' INT; trap 'sig=TERM' TERM; trap 'sig=HUP' HUP
  for (( k = 1; k < jobs; k++ )); do
    # set -m dá a cada trabalhador um grupo de processos próprio: _par_stop derruba ele e os filhos, e só eles
    set -m; { _par_worker "${k}" "${BASHPID}"; } </dev/null >/dev/null 2>&1 & set +m
    _PAR_PIDS[k]=$!
  done
  trap 'exit 130' INT; trap - TERM HUP
  if [ -n "${sig}" ]; then kill -"${sig}" "$$"; fi
  _par_bind
}

# troca a regra pela espera do resultado; chamada de novo depois das definições tardias, que desfazem a troca
_par_bind() {
  [ -n "${_PAR_DIR}" ] || return 0
  local r
  for r in "${_PAR_RULES[@]}"; do
    [ -z "${_PAR_BOUND[${r}]:-}" ] && [ -n "${_PAR_DEF[${r}]:-}" ] || continue
    [ "$(declare -f "${r}")" = "${_PAR_DEF[${r}]}" ] || continue
    eval "${r}() { _par_join ${r}; }"
  done
}

_par_dead() { echo "NÃO MEDIDO: $1 — $2"; }

_par_join() {  # $1=regra — devolve o mesmo que a regra devolveria em série
  local r="$1" base="${_PAR_DIR}/$1" rc="" us=0 owner t0="${SECONDS}" h s t na n seen
  _PAR_BOUND["${r}"]=1
  if ln -s parent "${base}.claim" 2>/dev/null || [ ! -L "${base}.claim" ]; then
    eval "${_PAR_DEF[${r}]}"; "${r}"; return     # ninguém pegou: roda aqui, em série
  fi
  owner="$(readlink "${base}.claim")"
  while [ ! -f "${base}.done" ]; do
    if ! kill -0 "${_PAR_PIDS[${owner}]:-0}" 2>/dev/null; then
      [ -f "${base}.done" ] && break             # terminou entre as duas leituras
      _par_dead "${r}" "o trabalhador ${owner} do lint morreu antes de entregar o resultado"; return 2
    fi
    if [ $(( SECONDS - t0 )) -ge "${ONION_LINT_JOB_TIMEOUT_S:-1800}" ]; then
      _par_dead "${r}" "a espera passou de ${ONION_LINT_JOB_TIMEOUT_S:-1800} s (ONION_LINT_JOB_TIMEOUT_S)"; return 2
    fi
    sleep 0.1
  done
  read -r rc us < "${base}.done" || true
  if [ "${_LT_ON}" -eq 1 ]; then _LT_JOB_US="${us}"; fi
  [[ "${rc}" =~ ^[0-9]+$ ]] || { _par_dead "${r}" "resultado ilegível do trabalhador ${owner}"; return 2; }
  h=""; if [ -f "${base}.state" ]; then read -r h s t na < "${base}.state" || true; fi
  # «não se aplica» sai uma vez por regra no lint inteiro: a linha que o pai já imprimiu não se repete
  seen=""; for n in ${na:-}; do if [ -n "${RULE_NA_SEEN[${n}]:-}" ]; then seen="${seen}|${n}"; fi; done
  if [ -n "${seen}" ]; then grep -vE "^NÃO SE APLICA: REGRA (${seen#|}) \(" "${base}.out" || true; else cat "${base}.out"; fi
  if [ -s "${base}.err" ]; then cat "${base}.err" >&2; fi
  if [ -s "${base}.hard" ]; then cat "${base}.hard" >> "${ONION_LINT_HARD_FILE}"; fi
  if [ "${rc}" -ne 0 ]; then echo "NÃO MEDIDO: ${r} — a regra morreu no trabalhador ${owner} (rc=${rc})" >&2; return "${rc}"; fi
  [[ "${h} ${s:-} ${t:-}" =~ ^[0-9]+\ [0-9]+\ [0-9]+$ ]] || { _par_dead "${r}" "a regra saiu sem entregar as contagens"; return 2; }
  n="$(grep -c '^VIOLATION: ' "${base}.out" || true)"
  [ "${n}" -ge "${t}" ] || { _par_dead "${r}" "contou ${t} violações e a saída traz ${n}"; return 2; }
  HARD_COUNT=$(( HARD_COUNT + h )); SOFT_COUNT=$(( SOFT_COUNT + s )); TOTAL_COUNT=$(( TOTAL_COUNT + t ))
  for n in ${na:-}; do
    [ -z "${RULE_NA_SEEN[${n}]:-}" ] || continue
    RULE_NA_SEEN["${n}"]=1; NA_COUNT=$(( NA_COUNT + 1 )); NA_RULES="${NA_RULES:+${NA_RULES}, }${n}"
  done
  return 0
}

_par_stop() {  # encerra os trabalhadores (o grupo de cada um) e apaga a pasta
  local p d="${_PAR_DIR}"
  _PAR_DIR=""
  for p in "${_PAR_PIDS[@]}"; do kill -KILL -- "-${p}" 2>/dev/null || true; done
  { for p in "${_PAR_PIDS[@]}"; do wait "${p}" || true; done; } 2>/dev/null
  rm -rf "${d}" || true
}

# ===========================================================================
# EXECUÇÃO DAS CHECAGENS
# ===========================================================================
echo "=== Onion Lint — iniciando validação em ${CLAUDE_DIR} ==="
echo ""

if [ "${FIX_MODE}" -eq 1 ]; then
  run_backlog_projection_fix
  run_inventory_fixes
  if [ "${FIXED_FILES}" -gt 0 ]; then
    echo "=== --fix: ${FIXED_FILES} arquivo(s) realinhado(s) à SSOT ==="
    for entry in "${FIX_LOG[@]}"; do echo "  ${entry}"; done
    echo ""
  else
    echo "=== --fix: nenhuma frase-de-total divergente (já em sincronia) ==="
    echo ""
  fi
fi

# PRIMEIRA de todas por desenho: se a varredura está cega, o veredito de qualquer
# regra abaixo é vacuidade — a mesma razão pela qual o /meta:kg-freshness checa
# legibilidade antes de emitir veredito sobre um grafo.
check_scan_sanity

_par_start    # as regras lentas começam aqui; a chamada de cada uma segue no lugar dela

check_agent_frontmatter
check_agent_tool_names
check_template_dialect
check_metaspec_dialect
check_command_description
check_no_gpt4_model
check_line_limits
check_kebab_case_filenames
check_no_worker_orchestrator_agent
check_branch_agent_distinction
check_rules_pathscoped
check_inventory_sync

# REGRA 64 — Compose sem bind local ou com segredo em fallback literal [HARD]
# previne: porta publicada em todas as interfaces (o Docker ignora o firewall do HOST — ufw/iptables
# do host não seguram a DOCKER-USER chain) e serviço subindo com senha conhecida quando o .env falta.
#
# Gatilho MEDIDO, e a classe tem DUAS instâncias (um caso é caso, dois é classe): dois adotantes
# distintos, 2026-08 — compose commitado com porta sem prefixo e/ou segredo de fallback (achados
# redigidos no core privado; run wf_2349bf29-ea0). Nomes ficam FORA desta superfície: ela vendoriza.
# Nuance medida com o maestro (2026-08-31): em produção AWS, security groups ficam FORA do host e
# não são furados pelo Docker — mas dev local/VPS/CI não têm SG, e o fallback de segredo viaja
# INTACTO para qualquer ambiente. Por isso as duas metades são HARD.
# Escopo: docker-compose*.yml RASTREADOS pelo git (untracked é rascunho local, não artefato).
# Cura: prefixo de bind (`127.0.0.1:HOST:CONT`) e `${VAR:?mensagem}` no lugar de `${VAR:-literal}`
# para variáveis *PASSWORD*/*SECRET*/*TOKEN*/*KEY*. Acesso externo legítimo → túnel, não bind 0.0.0.0.
check_compose_exposure() {
  # CATRACA (2026-08-31, dogfood do 1º update de adotante): a 1ª forma era HARD puro e acertou 38
  # violações LEGADAS num adotante de uma vez — guarda sem catraca sobre dívida pré-existente pune
  # quem obedece e ensina o --no-verify. Padrão das irmãs (R49/kb-vendored): baseline PASSIVO que
  # SÓ ENCOLHE — chave nova = HARD; chave tolerada = conta no aviso SOFT; a métrica é diminuir.
  local BASELINE="${REPO_ROOT}/.claude/validation/compose-exposure-baseline.txt"
  local f line n key tolerated=0
  _key() { printf '%s::%s' "$1" "$(printf '%s' "$2" | sed 's/[[:space:]]//g' | sha1sum | cut -c1-12)"; }
  _hit() { # $1=arquivo $2=linha-conteudo $3=mensagem
    key="$(_key "$1" "$2")"
    if [ -f "${BASELINE}" ] && grep -qF "${key}" "${BASELINE}"; then
      tolerated=$((tolerated+1)); return
    fi
    violation "HARD" "$1" "$3 [chave ${key} — legado pré-existente entra no baseline via regen-baselines; NOVO nunca]"
  }
  while IFS= read -r f; do
    [ -f "${REPO_ROOT}/${f}" ] || continue
    while IFS= read -r line; do
      n="${line%%:*}"
      _hit "${f}" "${line#*:}" "REGRA 64 (linha ${n}): porta publicada SEM prefixo de bind — o Docker abre em 0.0.0.0 e ignora o firewall do host. Use 127.0.0.1:HOST:CONTAINER"
    done < <(grep -nE '^[[:space:]]*-[[:space:]]*"?[0-9]+:[0-9]+"?[[:space:]]*(#.*)?$' "${REPO_ROOT}/${f}" || true)
    while IFS= read -r line; do
      n="${line%%:*}"
      _hit "${f}" "${line#*:}" "REGRA 64 (linha ${n}): variável de segredo com FALLBACK LITERAL — sem .env o serviço sobe com credencial conhecida. Troque \${VAR:-literal} por \${VAR:?defina no .env}"
    done < <(grep -inE '(PASSWORD|SECRET|TOKEN|_KEY)[A-Z_]*[=:][^#]*\$\{[A-Z_]+:-[^}]+\}' "${REPO_ROOT}/${f}" || true)
  done < <(git -C "${REPO_ROOT}" ls-files 'docker-compose*.yml' '*/docker-compose*.yml' 2>/dev/null)
  if [ "${tolerated}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/compose-exposure-baseline.txt" "REGRA 64: ${tolerated} exposição(ões) de compose LEGADAS toleradas pelo baseline — a métrica de saúde é este número DIMINUINDO (cure com bind 127.0.0.1: e \${VAR:?}; a chave sai do baseline junto)"
  fi
}

check_generated_projection_sync
check_harvest_names_removed_nodes
check_compose_exposure
check_claude_md_counts
check_site_inventory_sync
check_capability_conformance
check_role_bundle_sync
check_moat_boundary
check_bundled_command_script_deps
check_graph_sync
check_federation_map_sync
check_federation_console_sync
check_agent_card_sync
check_outbox_channel_exists
check_no_direct_provider_calls
check_abstraction_methods_exist
check_context_freshness_stamp
check_inventory_total_drift
check_model_version_fora_da_ssot
check_kg_read_index_sync
check_kg_edit_saw_confirmed
check_door_staleness
check_door_role_parity
check_kb_applies_to
check_mutant_leftover
check_announce_zero_claim
check_workflows_parse
check_workflow_job_needs_checkout
check_frontmatter_scalar_colon
check_no_claude_docs
check_evolution_links
check_knowledge_base_links
check_research_kg
check_kg_provenance_coverage

# REGRA 65 — Radar de mundo com baseline DATADA por eixo [SOFT]
# previne: decidir estratégia com percepção externa vencida SEM AVISO — o modo-de-falha medido no
# programa MAESTRO-VIVO (2026-08-31): 7 instrumentos de introspecção, zero de percepção externa, e
# o eixo mais velho (panorama de modelos) com 65 dias citando um lineup já superado. O desenho segue
# o padrão da REGRA 62: a máquina DETECTA a idade no lint, o humano dispara a rodada (/meta:radar) —
# nunca cron/auto-start (MOAT W7). Opt-in pela PRESENÇA de docs/onion/radar-baselines.yaml
# (superfície do core; adotante sem o arquivo não recebe a regra PELO GATE — mas RECEBE a bancada:
# o selftest sintetiza a própria fixture via ONION_RADAR_BASELINES, então a regra é exercitada em
# todo adotante pelo caminho da bancada; por isso a degradação de ambiente é SOFT, nunca HARD).
# Arquivo presente e ilegível é
# HARD fail-loud: guarda que não sabe o que cobrar jamais afirma conformidade (P0 da REGRA 30).
check_radar_staleness() {
  local bl="${ONION_RADAR_BASELINES:-${REPO_ROOT}/docs/onion/radar-baselines.yaml}"
  [ -f "${bl}" ] || return 0
  local stale_days="${RADAR_STALE_DAYS:-45}"
  local today_epoch; today_epoch=$(date +%s)
  local axes=0 stale=0 axis="" lr="" nr="" has_nr=0 seen_lr=0 _t=""
  # Eixo ABERTO E NUNCA RODADO (2026-10-26, abertura do E7 por decisão do maestro): até aqui o eixo sem
  # data era pulado EM SILÊNCIO (o laço só contava linha com data) — medido: um eixo novo nascia invisível
  # à regra. Agora cada eixo fecha na troca de `- id:` (ou no fim do arquivo): sem data, é SOFT nomeando o
  # eixo, com o motivo declarado em `never_run:` quando há; data E `never_run:` juntos também é SOFT (o
  # carimbo de nunca-rodado sobreviveu à 1ª rodada). Nunca HARD: eixo recém-aberto não é defeito do arquivo.
  # Só o eixo DECLARADO nunca-rodado conta como legível: um arquivo cujos eixos perderam todos a data por
  # erro de digitação (`lastrun:`) segue HARD "SEM eixos legíveis" (achado da passada adversarial).
  _r65_flush() {
    [ -n "${axis}" ] || return 0
    if [ "${seen_lr}" -eq 0 ]; then
      if [ "${has_nr}" -eq 1 ]; then
        axes=$((axes+1))
        violation "SOFT" "${bl}" "REGRA 65: eixo '${axis}' do radar de mundo NUNCA RODOU (declarado: ${nr}) — sem baseline não há percepção externa a cobrar pela idade; a 1ª rodada é do maestro: /meta:radar ${axis}"
      else
        violation "SOFT" "${bl}" "REGRA 65: eixo '${axis}' sem data de rodada e sem 'never_run:' declarado — a idade dele não é medida; declare 'never_run: <motivo>' ou rode /meta:radar ${axis}"
      fi
    elif [ "${has_nr}" -eq 1 ]; then
      violation "SOFT" "${bl}" "REGRA 65: eixo '${axis}' tem data de rodada E 'never_run:' — o carimbo de nunca-rodado sobreviveu à rodada; remova o never_run"
    fi
    # `return 0` explícito: a função é chamada como comando solto sob `set -e`, e o rc dela não pode
    # depender do último `violation` ou do `elif` que não casou (defesa; a morte medida na 1ª versão era
    # outra, o `pinned_cc` abaixo).
    return 0
  }
  while IFS= read -r line; do
    # linha de COMENTÁRIO não é chave: sem este corte, "# ... never_run: ..." ou "# last_run: ..." num
    # comentário virava declaração (achado da passada adversarial, latente no arquivo vivo).
    _t="${line#"${line%%[![:space:]]*}"}"
    [ "${_t#\#}" = "${_t}" ] || continue
    case "${line}" in
      *"- id: "*) _r65_flush; axis="${line#*- id: }"; lr=""; nr=""; has_nr=0; seen_lr=0 ;;
      *"never_run:"*)
        has_nr=1
        nr="${line#*never_run:}"; nr="${nr#"${nr%%[![:space:]]*}"}"
        case "${nr}" in
          \"*) nr="${nr#\"}"; nr="${nr%%\"*}" ;;     # entre aspas: o # de dentro é texto
          \'*) nr="${nr#\'}"; nr="${nr%%\'*}" ;;
          *)   nr="${nr%%#*}"; nr="${nr%"${nr##*[![:space:]]}"}" ;;
        esac
        [ -n "${nr}" ] || nr="(sem motivo)" ;;
      *"last_run: "*)
        lr="${line#*last_run: }"
        axes=$((axes+1)); seen_lr=1
        if ! grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' <<< "${lr}"; then
          violation "HARD" "${bl}" "REGRA 65: eixo '${axis}' com last_run ilegível ('${lr}') — baseline datada é o contrato; corrija ou remova o eixo"
          continue
        fi
        # Portabilidade (emenda do Elenxo 2026-08-31): GNU date -d → BSD date -j → awk/mktime.
        # O formato JA foi provado por regex acima; se nenhum date/awk parseia, o defeito é do
        # AMBIENTE, não do artefato — degrade SOFT declarando que a idade NÃO foi medida (P0 da
        # REGRA 30: guarda que não sabe medir declara, nunca reprova o arquivo).
        local lr_epoch
        lr_epoch=$(LC_ALL=C date -d "${lr}" +%s 2>/dev/null \
          || LC_ALL=C date -j -f '%Y-%m-%d' "${lr}" +%s 2>/dev/null \
          || awk -v d="${lr}" 'BEGIN{split(d,a,"-"); print mktime(a[1]" "a[2]" "a[3]" 12 0 0)}' 2>/dev/null \
          || echo 0)
        if [ -z "${lr_epoch}" ] || [ "${lr_epoch}" -le 0 ]; then
          violation "SOFT" "${bl}" "REGRA 65: idade do eixo '${axis}' NÃO MEDIDA neste ambiente (date sem -d/-j e awk sem mktime) — degradação declarada, não conformidade"
          continue
        fi
        local age=$(( (today_epoch - lr_epoch) / 86400 ))
        if [ "${age}" -gt "${stale_days}" ]; then
          stale=$((stale+1))
          violation "SOFT" "${bl}" "REGRA 65: eixo '${axis}' do radar de mundo está VELHO (${age}d > ${stale_days}d) — a percepção externa venceu; rode /meta:radar ${axis}"
        fi
        ;;
    esac
  done < "${bl}"
  _r65_flush
  if [ "${axes}" -eq 0 ]; then
    violation "HARD" "${bl}" "REGRA 65: arquivo de baselines presente mas SEM eixos legíveis — fail-loud, nunca conformidade por ausência"
  fi
  # Gatilho de VERSÃO (ordem do maestro, 2026-08-31: "sempre ver se as estratégias estão adequadas"
  # a cada versão do Claude Code — mecanizado, não lembrado): se a baseline E3 declara cc_version e
  # o binário instalado difere, a plataforma mudou desde a última rodada de estratégia → SOFT.
  # Sem binário `claude` no ambiente (ex.: CI) não há o que comparar — silêncio deliberado.
  # PROCESSO > DISCO (medido 2026-09-02): o auto-updater troca o binário com a sessão viva; a sessão
  # do maestro rodou 2.1.247 por 6 dias com o disco em 2.1.258 e esta regra dizia "instalado=2.1.258".
  # Picker, hooks e capacidades refletem o PROCESSO — quando o lint roda DENTRO de uma sessão
  # (pre-commit), a versão que importa é a do processo (CLAUDE_CODE_EXECPATH); e processo ≠ disco
  # é um 2º SOFT próprio, porque a cura é outra (reiniciar a sessão, não rodar o radar).
  local pinned_cc installed_cc disk_cc proc_cc exec_path
  # `|| true` (medido 2026-10-26): sem `cc_version:` no arquivo o grep devolve 1, o pipefail propaga e o
  # `set -e` MATAVA o lint aqui, depois de emitir os avisos de idade e antes do sumário. O arquivo vivo tem
  # a chave e nunca disparou; toda fixture da bancada sem ela morria, e os casos que só olhavam a saída
  # (o "silêncio" do eixo fresco) passavam mesmo assim.
  pinned_cc=$(grep -oE 'cc_version:[[:space:]]*"[0-9][0-9.]*"' "${bl}" | head -1 | grep -oE '[0-9][0-9.]*' || true)
  exec_path="${ONION_CC_EXECPATH-${CLAUDE_CODE_EXECPATH:-}}"   # `-` e não `:-`: override DEFINIDO-vazio isola a bancada do vazamento da sessão
  [ -n "${exec_path}" ] && proc_cc=$(printf '%s' "${exec_path##*/}" | grep -oE '^[0-9]+\.[0-9]+\.[0-9]+' || true)
  if command -v "${ONION_CC_BIN:-claude}" >/dev/null 2>&1; then
    disk_cc=$("${ONION_CC_BIN:-claude}" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
  fi
  local src_label="instalado"
  installed_cc="${disk_cc:-}"
  if [ -n "${proc_cc:-}" ]; then installed_cc="${proc_cc}"; src_label="processo"; fi
  if [ -n "${pinned_cc}" ] && [ -n "${installed_cc}" ] && [ "${installed_cc}" != "${pinned_cc}" ]; then
    violation "SOFT" "${bl}" "REGRA 65: Claude Code mudou de versão desde a última rodada de estratégia (rodada=${pinned_cc}, ${src_label}=${installed_cc}) — adequação não re-medida; rode /meta:radar E3-claude-code-delta"
  fi
  if [ -n "${proc_cc:-}" ] && [ -n "${disk_cc:-}" ] && [ "${proc_cc}" != "${disk_cc}" ]; then
    violation "SOFT" "${bl}" "REGRA 65: esta sessão roda o Claude Code ${proc_cc} mas o disco já tem ${disk_cc} — picker/hooks/capacidades refletem o PROCESSO; reinicie a sessão (anote o id da sessão (/status) ANTES do /exit e retome pelo id exato: bash ops/session-open.sh <nome> --resume <id> (core-only; fora do core, claude --resume <id>), nunca --continue) antes de medir adequação"
  fi
}

# REGRA 65b — baseline de modelo da SESSÃO legível (session_models no eixo E6) [HARD]
# previne: a guarda PreModelSwitch (premodelswitch-guard.sh) se desarmar por OMISSÃO — sem a chave, a
# guarda faz fail-loud no /model (libera sem conferir e avisa, desde 2026-12-22; antes vetava tudo) e este gate acusa ANTES, no lint. Escopo: o arquivo REAL
# do core (ONION_SESSION_MODELS_FILE só para a bancada) — os fixtures da REGRA 65 (ONION_RADAR_BASELINES)
# não carregam a chave e não devem disparar isto. Sem o arquivo (adotante) = silêncio: a guarda desarma.
check_session_models_baseline() {
  local f="${ONION_SESSION_MODELS_FILE:-${REPO_ROOT}/docs/onion/radar-baselines.yaml}"
  [ -f "${f}" ] || return 0
  local n
  n=$(awk '/^[[:space:]]*session_models:[[:space:]]*(#.*)?$/ {f=1; next} f && /^[[:space:]]*-[[:space:]]*/ {c++; next} f {f=0} END{print c+0}' "${f}")
  if [ "${n}" -eq 0 ]; then
    violation "HARD" "${f}" "REGRA 65: baseline presente mas SEM 'session_models:' legível (eixo E6) — a guarda PreModelSwitch não sabe o que cobrar e libera toda troca sem conferir (fail-loud); declare o lineup admitido como modelo da sessão"
  fi
}


# REGRA 67 — Grafo de pesquisa com REVISITA carimbada (meta.review_after) [SOFT]
# previne: pesquisa que envelhece em silêncio — 27 grafos em docs/evolution/research/ sem nenhuma data de
# revisita (medido 2026-09-02, meta-research-lens). Irmã da REGRA 65 (eixos do radar têm last_run; o diário
# tem review_after; o grafo de pesquisa não tinha nada). CATRACA sem retro-ruído: exige a chave só em grafo
# NOVO (meta.baseline >= 2026-09-02); nos antigos só acusa se a chave existir e estiver vencida. A máquina
# detecta, o maestro roda /onion-research --revisit (F4) — nunca cron (MOAT W7). Dir sobrescrevível para a
# bancada (ONION_RESEARCH_KG_DIR); sem o dir (adotante) = silêncio.
check_research_kg_review_after() {
  local dir="${ONION_RESEARCH_KG_DIR:-${REPO_ROOT}/docs/evolution/research}"
  [ -d "${dir}" ] || return 0
  local today; today=$(date +%F)
  local f base ra
  while IFS= read -r f; do
    [ -f "${f}" ] || continue
    base=$(grep -m1 -oE '^\s*baseline:\s*[0-9]{4}-[0-9]{2}-[0-9]{2}' "${f}" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' || true)
    ra=$(grep -m1 -oE '^\s*review_after:\s*[0-9]{4}-[0-9]{2}-[0-9]{2}' "${f}" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' || true)
    if [ -z "${ra}" ]; then
      if [ -n "${base}" ] && [ "${base}" \> "2026-09-01" ]; then
        violation "SOFT" "${f}" "REGRA 67: grafo de pesquisa NOVO (baseline ${base}) sem meta.review_after — carimbe a revisita (ferramenta 30d · modelos 45d · mercado 90d · benchmark 120d · doutrina 12m); doutrina: common/prompts/research-doctrine.md"
      fi
    elif [ "${ra}" \< "${today}" ]; then
      violation "SOFT" "${f}" "REGRA 67: revisita VENCIDA (review_after ${ra} < hoje ${today}) — o conhecimento deste grafo pode estar caduco; re-meça (/meta:kg-freshness nos nós PROD; /onion-research --revisit no externo) e carimbe de novo"
    fi
  done < <(find "${dir}" -mindepth 2 -maxdepth 2 -name '*.kg.yaml' 2>/dev/null | sort)
}

# REGRA 68 — Confiança alta com fonte fraca [SOFT]
# previne: evidência externa "confirmada" com confidence >= 0.8 apoiada em fonte de baixa autoridade
# (source_tier <= 3 na escala DREAM 1-10) ou em blog de FORNECEDOR SOBRE CONCORRENTE (source_kind
# vendor-on-competitor — toda comparação de ferramentas de busca lida em 2026-09-02 era de concorrente
# direto). Opt-in pela PRESENÇA dos campos: nó sem source_tier/source_kind é silêncio (não retro-reprova
# os 80+ grafos). Doutrina: common/prompts/research-doctrine.md cláusula 7.
check_kg_source_tier_confidence() {
  local dir="${ONION_RESEARCH_KG_DIR:-${REPO_ROOT}/docs/evolution/research}"
  [ -d "${dir}" ] || return 0
  local f file nid conf tier kind rows
  while IFS= read -r f; do
    [ -f "${f}" ] || continue
    rows="$(awk -v F="${f}" '
      function flush(){ if(id!="" && conf!="" && (tier!="" || kind!="")){
          c=conf+0; t=(tier==""?99:tier+0);
          if(c>=0.8 && (t<=3 || kind=="vendor-on-competitor")) printf "%s\t%s\t%s\t%s\t%s\n", F,id,conf,(tier==""?"-":tier),(kind==""?"-":kind) } }
      /^[[:space:]]*-[[:space:]]+id:[[:space:]]*/ { flush(); id=$0; sub(/^[[:space:]]*-[[:space:]]+id:[[:space:]]*/,"",id); conf="";tier="";kind=""; next }
      /^[[:space:]]*confidence:[[:space:]]*/ { conf=$0; sub(/^[[:space:]]*confidence:[[:space:]]*/,"",conf); sub(/[[:space:]]*#.*$/,"",conf) }
      /^[[:space:]]*source_tier:[[:space:]]*/ { tier=$0; sub(/^[[:space:]]*source_tier:[[:space:]]*/,"",tier); sub(/[[:space:]]*#.*$/,"",tier) }
      /^[[:space:]]*source_kind:[[:space:]]*/ { kind=$0; sub(/^[[:space:]]*source_kind:[[:space:]]*/,"",kind); sub(/[[:space:]]*#.*$/,"",kind); gsub(/["'"'"']/,"",kind) }
      END{ flush() }' "${f}")"
    while IFS=$'\t' read -r file nid conf tier kind; do
      [ -n "${file}" ] || continue
      violation "SOFT" "${file}" "REGRA 68: nó ${nid} tem confidence ${conf} com fonte fraca (source_tier ${tier}, source_kind ${kind}) — confiança alta exige fonte primária/alta autoridade ou corroboração cruzada; rebaixe a confiança ou cite a primária (doutrina: research-doctrine.md §7)"
    done <<< "${rows}"
  done < <(find "${dir}" -mindepth 2 -maxdepth 2 -name '*.kg.yaml' 2>/dev/null | sort)
}


# REGRA 89 — Rodada de radar selada reconcilia o corpus que superou (Aufhebung), com catraca [SOFT]
# previne: a UNICA divida deste corpus que piora sozinha — rodada de radar selada como baseline sem
#   escrever o que DERRUBOU. Sem a reconciliacao, o corpus superado segue vencendo a revisita da
#   REGRA 67 para sempre, e cada rodada nova adiciona mais um orfao. Medido 2026-09-23: 2 de 6.
# A guarda vive em `radar-aufhebung-check.sh` (o POR QUE inteiro esta la, inclusive a razao de ela
# aceitar `supersedes_none` e `external_edges` com SUPERSEDES, contrato v4.3). Extraida em vez de inline por dois motivos: e o
# molde da casa (door-staleness, identifier-language), e a bancada consegue exercita-la em segundos
# em vez de rodar o lint INTEIRO quatro vezes — a 1a versao inline custava 12+ min numa familia so.
_R89_BASE="${REPO_ROOT}/.claude/validation/radar-aufhebung-baseline.txt"
check_radar_aufhebung() {
  local sc="${SCRIPT_DIR}/radar-aufhebung-check.sh"
  [ -f "${sc}" ] || return 0
  local out rc=0
  out="$(bash "${sc}" "${REPO_ROOT}" 2>&1)" || rc=$?
  if [ "${rc}" -ne 0 ]; then
    violation "HARD" ".claude/validation/radar-aufhebung-check.sh" "REGRA 89 (Rodada de radar selada reconcilia o corpus que superou (Aufhebung), com catraca): a guarda nao pode julgar — $(printf '%s' "${out}" | head -1)"
    return 0
  fi
  # CHAVEADO, nao contagem: com teto numerico, uma rodada NOVA sem Aufhebung entrando junto com
  # uma velha reconciliada mantinha o total igual e passava despercebida. A catraca compara
  # CONJUNTOS — entrada nao-tolerada e HARD mesmo com o numero parado.
  local tolerated=""
  # `|| true` NAO e decoracao: com o baseline VAZIO (o caso da porta publica, medido 2026-09-23) o
  # `grep -v` nao casa nada, devolve 1, a lista `&&` termina em falha e o `set -e` da linha 74 MATA
  # o lint aqui — sem imprimir nada. O rc virava 1 e o CI o lia como "achou HARD": o gate morto
  # disfarcado de veredito. Baseline vazio e MISSING agora sao o mesmo caminho (tolerated="").
  # A7 (revisor independente, 2026-09-24): o `|| true` engolia tambem "existe e NAO e legivel", e o
  # PRODUTOR irmao (radar-aufhebung-check.sh:108) trata esse caso como classe propria: `[ -r ] ||
  # exit 2` com "nao pude julgar (≠ zero)". O efeito do `|| true` e fail-CLOSED (tolerated="" faz
  # tudo virar HARD), entao nao havia falso-verde — mas o operador recebia enxurrada de HARD espurios
  # em vez do rotulo certo, e a unica pista era um `Permission denied` no stderr que o
  # `lint-summary.sh` nem le. Agora o consumidor fala a mesma lingua do produtor.
  if [ -e "${_R89_BASE}" ] && [ ! -r "${_R89_BASE}" ]; then
    violation "HARD" "${_R89_BASE#"${REPO_ROOT}/"}" "REGRA 89 (Rodada de radar selada reconcilia o corpus que superou (Aufhebung), com catraca): o baseline da catraca EXISTE e NAO e legivel — NAO PUDE JULGAR (≠ zero tolerado). Conserte a permissao; sem ler o baseline nao se sabe o que esta tolerado."
    return 0
  fi
  [ -f "${_R89_BASE}" ] && tolerated="$(grep -vE '^[[:space:]]*(#|$)' "${_R89_BASE}" || true)"
  local fresh=0 line tag val
  while IFS=$'\t' read -r tag val; do
    case "${tag}" in
      PONTEIRO-QUEBRADO)
        violation "HARD" "docs/onion/radar-baselines.yaml" "REGRA 89 (Rodada de radar selada reconcilia o corpus que superou (Aufhebung), com catraca): a baseline aponta 'kg: ${val}', que NAO EXISTE — a rodada sai da conta sem ninguem saber. Corrija o ponteiro ou remova o eixo"
        ;;
      SEM-AUFHEBUNG)
        # here-string, nao pipe: `<produtor> | grep -q` sob pipefail e corrida (o leitor fecha
        # cedo, o escritor toma EPIPE). A guarda shell-pipefail da casa pegou este sitio no CI.
        if grep -qxF "${val}" <<< "${tolerated}"; then
          : # passivo conhecido, contabilizado no resumo abaixo
        else
          fresh=$((fresh + 1))
          violation "HARD" "${val}" "REGRA 89 (Rodada de radar selada reconcilia o corpus que superou (Aufhebung), com catraca): rodada selada SEM Aufhebung e FORA do baseline — a catraca SO ENCOLHE. Reconcilie (no novo + SUPERSEDES datado), ou declare no bloco meta 'supersedes_none: <razao>' se nao derrubou nada, ou, se a Aufhebung e cross-file, 'external_edges:' no topo com '- to: <grafo>#<no>' e 'edge_type: SUPERSEDES' (contrato v4.3; a chave velha supersedes_external nao conta mais: migre com kg-migrate-v3.py --external-edges (core-only)). Declaracao SEM VALOR nao conta"
        fi
        ;;
    esac
  done <<< "${out}"
  local n_tol; n_tol="$(grep -c . <<< "${tolerated}" || true)"
  if [ "${fresh}" -eq 0 ] && [ "${n_tol:-0}" -gt 0 ]; then
    violation "SOFT" "${_R89_BASE#"${REPO_ROOT}/"}" "REGRA 89 (Rodada de radar selada reconcilia o corpus que superou (Aufhebung), com catraca): [radar-aufhebung/PASSIVO] ${n_tol} rodada(s) selada(s) sem Aufhebung toleradas pelo baseline — a metrica de saude e esta LISTA encolhendo (reconcilie uma e regenere: bash .claude/validation/radar-aufhebung-check.sh . --emit-baseline)"
  fi
}


# REGRA 69 — Roster de fontes com revisita vencida (docs/onion/radar-sources.yaml) [SOFT]
# previne: fonte de rotina (semanal/mensal/trimestral/anual) esquecida — o roster nasceu na F2 como DADO da
# doutrina de fontes; sem cobrança de idade vira lista decorativa. Cobra só fonte que DECLARA last_checked
# (opt-in por presença — o roster novo não nasce vermelho); a cadência vem do eixo (ou da própria fonte).
# A máquina detecta, o maestro roda /onion-research --revisit (MOAT W7: sem cron). Arquivo ausente = silêncio.
check_radar_sources_freshness() {
  local f="${ONION_RADAR_SOURCES:-${REPO_ROOT}/docs/onion/radar-sources.yaml}"
  [ -f "${f}" ] || return 0
  local today axis url cad age lc rows; today=$(date +%s)
  rows="$(awk -v F="${f}" -v today="${today}" '
    function days(c){ return c=="weekly"?7:c=="monthly"?30:c=="quarterly"?90:c=="yearly"?365:45 }
    function epoch(d,  a){ split(d,a,"-"); return mktime(a[1]" "a[2]" "a[3]" 00 00 00") }
    /^[[:space:]]*-[[:space:]]*id:[[:space:]]*/ { axis=$0; sub(/^[[:space:]]*-[[:space:]]*id:[[:space:]]*/,"",axis); acad="" }
    /^[[:space:]]*cadence:[[:space:]]*/ && !/url:/ { acad=$0; sub(/^[[:space:]]*cadence:[[:space:]]*/,"",acad) }
    /url:/ && /last_checked:/ {
      url=$0; sub(/.*url:[[:space:]]*"?/,"",url); sub(/"?[[:space:]]*,.*/,"",url)
      lc=$0; sub(/.*last_checked:[[:space:]]*"?/,"",lc); sub(/"?[[:space:]]*[,}].*/,"",lc)
      cad=acad; if ($0 ~ /cadence:/) { cad=$0; sub(/.*cadence:[[:space:]]*/,"",cad); sub(/[[:space:]]*[,}].*/,"",cad) }
      if (lc ~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) { age=int((today-epoch(lc))/86400); if (age>days(cad)) printf "%s\t%s\t%s\t%d\t%s\n", axis, url, cad, age, lc }
    }' "${f}")"
  while IFS=$'\t' read -r axis url cad age lc; do
    [ -n "${axis}" ] || continue
    violation "SOFT" "${f}" "REGRA 69: fonte do roster VENCIDA — eixo ${axis}, ${url} (cadência ${cad}, last_checked ${lc}, ${age}d) — re-leia na próxima rodada (/onion-research --revisit ou /meta:radar --axis ${axis}) e carimbe last_checked"
  done <<< "${rows}"
}

# REGRA 90 — Prosa de comando conhece os papéis que o script aceita [SOFT]
# previne: o par script×prosa dos comandos de co-evolução desencontrar — e ele JÁ desencontrou duas
#   vezes, em sentidos OPOSTOS: 2026-09-17 o script era estreito e a prosa larga (o core entregava
#   anúncio a uma porta que não podia responder; custou um sinal entregue à mão); 2026-09-25 o script
#   era largo e a prosa estreita (`co-relay.md` lido ao pé da letra mandava um `hub` PARAR, e a 1ª
#   sessão do adotante `hub` teve de inferir onde se encaixava — foi ELE quem reportou).
#   A assimetria é o ponto: a sessão lê a PROSA primeiro e o script nunca. Script certo com prosa
#   errada produz um agente que recusa o que a máquina permite, e isso não acende gate nenhum.
# A guarda vive em `command-role-parity-check.sh` (o POR QUE inteiro está lá, inclusive a fronteira
# declarada: ela mata o SILÊNCIO da prosa, não julga se a prosa descreve o papel corretamente).
# ⚠️ NASCE SOFT DE PROPÓSITO, e o gatilho de promoção está escrito: a classe já reincidiu duas vezes,
#    o que por doutrina desta casa bastaria para HARD — mas uma guarda que NUNCA rodou no CI nascer
#    bloqueante é o erro de 2026-09-20 (dependência nova introduzida sem medir quase reprovou todo PR).
#    PROMOVER A HARD quando ela tiver passado verde em ao menos uma leva de CI, ou na primeira vez que
#    alguém reincidir na classe COM a guarda no lugar — o que vier primeiro.
check_command_role_parity() {
  local sc="${SCRIPT_DIR}/command-role-parity-check.sh"
  [ -f "${sc}" ] || return 0
  local out rc=0
  out="$(bash "${sc}" "${REPO_ROOT}" 2>&1)" || rc=$?
  # rc 3 = a guarda declara que NÃO PUDE JULGAR; isso é informação, não silêncio.
  if [ "${rc}" -eq 3 ]; then
    violation "SOFT" ".claude/validation/command-role-parity-check.sh" "REGRA 90 (Prosa de comando conhece os papéis que o script aceita): a guarda não pôde julgar — ${out}"
    return 0
  fi
  [ "${rc}" -eq 0 ] && return 0
  while IFS= read -r l; do
    [ -n "${l}" ] || continue
    violation "SOFT" ".claude/commands/meta/" "REGRA 90 (Prosa de comando conhece os papéis que o script aceita): ${l#REGRA 90: }"
  done <<< "${out}"
}


check_radar_aufhebung
check_radar_sources_freshness
check_command_role_parity

# REGRA 70 — fallbackModel do settings.json é PROJEÇÃO da escada de modelos (eixo E6) [HARD]
# previne: a escada (session_models + session_floor em docs/onion/radar-baselines.yaml) e o fallback nativo do
# Claude Code (settings.json:fallbackModel, lista ordenada, dispara em sobrecarga) divergirem — a plataforma cairia
# num modelo fora da escada que a guarda PreModelSwitch registra (até 2026-12-22, vetava), ou fora do piso selado. A fonte é a escada; o settings é derivado
# (mesma doutrina da REGRA 62). Baseline sem escada = silêncio (adotante não nasce vermelho).
check_fallback_model_parity() {
  local bl="${ONION_RADAR_BASELINES:-${REPO_ROOT}/docs/onion/radar-baselines.yaml}"
  local st="${ONION_SETTINGS_JSON:-${REPO_ROOT}/.claude/settings.json}"
  [ -f "${bl}" ] && [ -f "${st}" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  if [ -n "${ONLY_PATH}" ]; then case "${ONLY_PATH}" in "${bl}"|"${st}") : ;; *) return 0 ;; esac; fi
  local expected actual
  expected="$(awk '
    /^[[:space:]]*session_models:[[:space:]]*(#.*)?$/ {f=1; next}
    f && /^[[:space:]]*-[[:space:]]*/ { sub(/^[[:space:]]*-[[:space:]]*/,""); sub(/[[:space:]]*#.*$/,""); gsub(/"/,""); if ($0!="") print; next }
    f { f=0 }
    /^[[:space:]]*session_floor:[[:space:]]*/ { sub(/^[[:space:]]*session_floor:[[:space:]]*/,""); sub(/[[:space:]]*#.*$/,""); gsub(/"/,""); if ($0!="") print }' "${bl}" 2>/dev/null | tail -n +2 | paste -sd, -)"
  [ -n "${expected}" ] || return 0
  actual="$(python3 -c 'import json,sys
d=json.load(open(sys.argv[1])); v=d.get("fallbackModel")
print(",".join(v) if isinstance(v,list) else (v or ""))' "${st}" 2>/dev/null || echo "?")"
  if [ "${expected}" != "${actual}" ]; then
    violation "HARD" "${st}" "REGRA 70: settings.json:fallbackModel [${actual:-<ausente>}] diverge da escada do eixo E6 [${expected}] — o fallback nativo cairia fora da guarda; projete: fallbackModel = session_models[1:] + session_floor"
  fi
}
check_fallback_model_parity

# REGRA 71 — Comando não declara model: no frontmatter — segue a escada da sessão [HARD]
# previne: o Claude Code 2.1.259 passou a HONRAR model: de comando em sessão interativa (radar E3 rodada 2, l.17):
# 96 comandos com `sonnet` viravam pedido de downgrade a cada invocação, vetado pela guarda. Tiering é dos AGENTES
# (worker), não do comando: o comando roda no modelo da sessão, que segue a escada do eixo E6. Opção A selada
# pelo maestro em 2026-09-03 (D_COMANDOS_SEM_MODEL_OU_NO_LINEUP).
check_commands_without_model() {
  local dir="${REPO_ROOT}/.claude/commands" f
  [ -d "${dir}" ] || return 0
  while IFS= read -r f; do
    if [ -n "${ONLY_PATH}" ] && [ "${ONLY_PATH}" != "${f}" ]; then continue; fi
    if awk 'NR==1&&$0!="---"{exit 1} /^---$/{c++; if(c==2)exit 1; next} c==1&&/^model:[[:space:]]/{found=1; exit 0} END{exit (found?0:1)}' "${f}" 2>/dev/null; then
      violation "HARD" "${f}" "REGRA 71: comando declara model: no frontmatter — comandos seguem a escada da sessão (E6); tiering é dos agentes. Remova a linha"
    fi
  done < <(find "${dir}" -name '*.md' -not -path '*/common/templates/*' 2>/dev/null | sort)
}

# ===========================================================================
# REGRA 76 — marketplace.json da raiz aponta o repo PÚBLICO e é projeção dos manifestos [HARD]
# previne: .claude-plugin/marketplace.json envelhecendo calado ou apontando um plugins/ local que o core não guarda mais
#   Medido 2026-09-04: o arquivo estava no formato pré-2026-09-04 (version 0.1.0 em todas as entradas,
#   sem displayName/category/tags) e nenhuma guarda o comparava ao gerador (a REGRA 37 (Mapa role→bundle (roles.yaml) consistente com os verticais) só faz grep).
#   Mesma classe da REGRA 62 (Projeção GERADA em sincronia com a fonte (docs/backlog.md)). REPENSADA na F4 das portas (2026-10-10, SAC-93): o `plugins/` versionado
#   saiu do core, e a raiz deixou de listar `./plugins/<nome>`. Agora ela é a projeção dos MANIFESTOS
#   (`generate-marketplace.sh --from-manifests`), com `source` apontando o subdiretório do plugin no repo
#   público — instalar pela raiz instala o PUBLICADO. Depende só de manifesto + face pública, então um PR
#   que muda o corpo de uma fonte bundlada não a toca. A metade da PUBLICAÇÃO (o catálogo do bundle bate
#   com a raiz) roda no /meta:publish onion-plugins (core-only) (plugin-bundle-check.sh). Cura:
#   marketplace-root-check.sh --write (temp+mv — redirecionar direto TRUNCA o arquivo antes de o gerador
#   ler o top-level); o pre-commit regenera quando um manifesto entra no commit.
# ===========================================================================
check_marketplace_root_sync() {
  local helper="${SCRIPT_DIR}/marketplace-root-check.sh"
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  _publishes_marketplace || return 0     # porta que não publica o catálogo (standalone/mini) — F2 das portas
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/.claude-plugin/marketplace.json|*/verticals/*.manifest.sh|*/generate-marketplace.sh|*/public-face.sh|*/marketplace-root-check.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local out sev cls path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev cls path msg; do
    [ -n "${sev}" ] || continue
    # só a DEFASAGEM segue o regime das projeções; ausente, gerador quebrado e source-local são HARD sempre
    if [ "${cls}" = desatualizado ]; then
      violation "$(_drift_sev)" "${REPO_ROOT}/${path}" "[marketplace-raiz/${cls}] $(_drift_tag)${msg}"
    else
      violation "HARD" "${REPO_ROOT}/${path}" "[marketplace-raiz/${cls}] ${msg}"
    fi
  done <<< "${out}"
}

# ===========================================================================
# REGRA 74 — Caminho .claude/ NU dentro de plugin só resolve no core, com catraca [HARD + SOFT]
# previne: baseline de passivo crescendo calado — um PR transformava ref NOVA (HARD) em PASSIVO (SOFT) acrescentando linha
#   F4 das portas (2026-10-10): a varredura dos plugins MONTADOS saiu para a publicação (plugin-bundle-check.sh,
#   passo 5d do /meta:publish (core-only)), porque o core não versiona mais plugins/. A CATRACA ficou aqui — a passada
#   adversarial da F4 mediu que ela tinha sumido de todo gate (achado I2): a raiz temporária da publicação não
#   é repo git, e nada mais comparava o baseline com origin/main. A catraca não precisa de bundle: compara
#   `plugin-bare-path-baseline.txt` com o de origin/main e reprova se CRESCEU. Só ela é julgada aqui.
# ===========================================================================
check_plugin_bare_path_ratchet() {
  local helper="${SCRIPT_DIR}/plugin-bare-path-check.sh"
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  _publishes_marketplace || return 0
  [ -f "${helper}" ] || return 0
  [ -f "${SCRIPT_DIR}/plugin-bare-path-baseline.txt" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in */plugin-bare-path-baseline.txt|*/plugin-bare-path-check.sh) : ;; *) return 0 ;; esac
  fi
  local out sev cls path msg
  out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>/dev/null || true)"
  while IFS=$'\t' read -r sev cls path msg; do
    [ "${cls}" = "CATRACA-VIOLADA" ] || continue
    violation "HARD" "${REPO_ROOT}/${path}" "[plugin-bare-path/${cls}] ${msg}"
  done <<< "${out}"
  return 0
}

# ===========================================================================
# REGRA 78 — `.kg.yaml` versionado é YAML VÁLIDO, com catraca [HARD + SOFT]
# previne: grafo que o kg-radar aceita (parser awk sobre TEXTO) e que qualquer consumidor com lib YAML rejeita
#   Medido 2026-09-06: CINCO .kg.yaml versionados com `kg-radar --integrity --schema` exit 0 e
#   `yaml.safe_load` estourando — aspas não escapadas em `label:`/`trace:`, barra invertida antes de
#   cifrão. O quinto foi escrito no PR que DENUNCIAVA a classe, dentro do label que a descreve: radar
#   verde, lint 0 HARD, CI verde, merge. Descrever a classe não protege contra ela.
#   Dano além da estética: a verdade do corpus passa a ser a do awk, não a do YAML — e foi essa fresta
#   que permitiu, na bancada do predicado de selo, forjar uma aresta REFUTES DENTRO de um `label: |`.
#   Cura é edição manual arquivo a arquivo, logo CATRACA: passivo no baseline = SOFT; novo = HARD.
#   Lógica em kg-yaml-validity-check.sh; baseline em kg-yaml-validity-baseline.txt.
# ===========================================================================
check_kg_yaml_validity() {
  local helper="${SCRIPT_DIR}/kg-yaml-validity-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*/kg-yaml-validity-check.sh|*/kg-yaml-validity-baseline.txt) : ;;
      *) return 0 ;;
    esac
  fi
  # ⚠️ A FIAÇÃO NÃO PODE ENGOLIR O `exit 2` DO HELPER. O padrão copiado dos irmãos
  #    (`... 2>/dev/null || true`) descarta código de saída E stderr — e nos irmãos isso é inócuo
  #    porque eles degradam para exit 0. Este helper NÃO: ele sai 2 dizendo NAO VERIFICADO quando
  #    PyYAML/git faltam, e PyYAML ausente é condição real medida nesta máquina. Com o `|| true`, a
  #    REGRA 78 simplesmente não rodava e o lint declarava gate limpo — zero violação, zero stderr.
  #    O mesmo anti-padrão já está descrito neste arquivo em `_gen_into`. Aqui o rc é LIDO.
  # ⚠️ rc capturado com `if cmd; then … else … fi`, não com atribuição solta — é o "Suspeito nº 1"
  #    que a bancada desta casa nomeia para morte-sob-`set -e`.
  #    ⚠️ CORREÇÃO DE UMA AFIRMAÇÃO MINHA: eu escrevi aqui que ESTA função derrubava o lint sem
  #    PyYAML. FALSO, e a medição que me convenceu estava viciada — eu rodava uma CÓPIA do lint em
  #    /tmp, o que muda `SCRIPT_DIR` e desvia o caminho inteiro. Medido in-tree nos dois lados:
  #    `origin/main` e esta branch abortam IGUALMENTE logo após a REGRA 39 quando falta `python3`.
  #    O defeito é PRÉ-EXISTENTE e maior que esta regra (o sumário nunca sai), e está registrado
  #    como fio aberto. O rigor abaixo continua valendo por si.
  local out err rc sev cls path msg
  err="$(mktemp 2>/dev/null || echo /dev/null)"; rc=0; out=""
  if out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${err}")"; then rc=0; else rc=$?; fi
  if [ "${rc:-0}" -ge 2 ] 2>/dev/null; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/kg-yaml-validity-check.sh" \
      "[kg-yaml/NAO-VERIFICADO] a guarda de validade YAML NÃO RODOU (rc=${rc}: $(head -1 "${err}" 2>/dev/null)) — o corpus não foi verificado; isto não é aprovação"
    rm -f "${err}"; return 0
  fi
  rm -f "${err}"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev cls path msg; do
    [ -n "${sev}" ] || continue
    case "${path}" in /*) : ;; *) path="${REPO_ROOT}/${path#./}" ;; esac
    violation "${sev}" "${path}" "[kg-yaml/${cls}] ${msg}"
  done <<< "${out}"
  # ⚠️ `return 0` EXPLÍCITO: o último `read` de um `while … done <<< …` devolve 1 (EOF) e a função
  #    herdaria rc=1. Os irmãos escapam por acidente (degradam para saída vazia e retornam antes do
  #    laço), não por desenho — aqui é explícito.
  return 0
}

# ===========================================================================
# REGRA 82 — Os dois leitores do corpus CONCORDAM sobre quem é nó [HARD + SOFT]
# previne: grafo válido em que o radar (awk sobre texto) e o PyYAML veem populações DIFERENTES
#   Sinal de campo do venda-direta-pdi (pin 5dcc706b2233), REPRODUZIDO no core em 30 segundos: um
#   `.kg.yaml` PERFEITAMENTE VÁLIDO com um nó `B_ESCONDIDO` escrito DENTRO do bloco `label: |` de
#   outro. PyYAML vê 2 nós; o kg-radar — QUE É QUEM EMITE O VEREDITO — anuncia 3, e o nó forjado
#   pesa na centralidade. Todos os gates verdes, inclusive a REGRA 78, que está CERTA: o arquivo é
#   YAML válido. A 78 fecha a metade SINTÁTICA; esta fecha a do CENSO.
#   Causa: o matcher do radar casa `- id:` com QUALQUER indentação dentro de `nodes:`, sem rastrear
#   blocos literais — permissividade correta para um motor awk, e o preço declarado da economia de
#   motores. Preço só é aceitável se alguém o cobrar.
#   ⚠️ O motor REPLICA a máquina de estados do radar linha a linha (requisito que o adotante
#   descobriu na pele: a 1ª guarda deles ancorava em dois espaços fixos e não via o nó forjado a
#   seis — media, saía 0, e não replicava nada). Catraca igual à da 78.
#   Lógica em kg-census-parity-check.sh; baseline em kg-census-parity-baseline.txt.
# ===========================================================================
check_kg_census_parity() {
  local helper="${SCRIPT_DIR}/kg-census-parity-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*/kg-census-parity-check.sh|*/kg-census-parity-baseline.txt|*/kg-radar.sh) : ;;
      *) return 0 ;;
    esac
  fi
  # ⚠️ O rc É LIDO, nunca engolido com `|| true` — este helper sai 2 dizendo NAO MEDIDO quando
  #    PyYAML/git faltam, e PyYAML ausente é condição REAL medida nesta máquina. Engolir o 2
  #    faria a regra não rodar e o lint declarar gate limpo: zero violação, zero stderr. É a
  #    mesma cicatriz que a irmã 78 carrega documentada.
  local out err rc sev cls path msg
  # ESCOPO REAL sob `--only`. Antes o filtro barrava a ENTRADA mas o helper varria os 128 grafos:
  # reportava violação de arquivo ALHEIO (que o chamador não pediu) e cobrava +22% por invocação,
  # em cada uma das 33 fixtures .kg.yaml rastreadas. Medido: 16,1s → 0,22s com o escopo ligado.
  local _scope=()
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml) _scope=(--file "${ONLY_PATH#"${REPO_ROOT}"/}") ;;
    esac
  fi
  err="$(mktemp 2>/dev/null || echo /dev/null)"; rc=0; out=""
  local _sset _sf _sout
  if [ -z "${ONLY_PATH}" ] && _sset="$(_kg_staged_scope)"; then
    # escopo staged: o helper aceita UM --file por chamada; roda por grafo staged (vazio = nada a julgar)
    while IFS= read -r _sf; do
      case "${_sf}" in *.kg.yaml) : ;; *) continue ;; esac
      if _sout="$(bash "${helper}" "${REPO_ROOT}" --format tsv --file "${_sf}" 2>"${err}")"; then :; else rc=$?; fi
      [ "${rc}" -ge 2 ] && break
      [ -n "${_sout}" ] && out+="${_sout}"$'\n'
    done <<< "${_sset}"
  elif out="$(bash "${helper}" "${REPO_ROOT}" --format tsv ${_scope+"${_scope[@]}"} 2>"${err}")"; then rc=0; else rc=$?; fi
  if [ "${rc:-0}" -ge 2 ] 2>/dev/null; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/kg-census-parity-check.sh" \
      "[kg-parity/NAO-MEDIDO] a guarda de paridade de censo NÃO RODOU (rc=${rc}: $(head -1 "${err}" 2>/dev/null)) — o corpus não foi confrontado; isto não é aprovação"
    rm -f "${err}"; return 0
  fi
  rm -f "${err}"
  [ -n "${out}" ] || return 0
  while IFS=$'\t' read -r sev cls path msg; do
    [ -n "${sev}" ] || continue
    case "${path}" in /*) : ;; *) path="${REPO_ROOT}/${path#./}" ;; esac
    violation "${sev}" "${path}" "[kg-parity/${cls}] ${msg}"
  done <<< "${out}"
  # `return 0` explícito: o último `read` devolve 1 (EOF) e a função herdaria rc=1.
  return 0
}

check_commands_without_model
check_research_kg_review_after
check_kg_source_tier_confidence
check_session_models_baseline
check_kg_verification_coverage
# REGRA 66 — Registro da federação validado no gate (members.yaml) [HARD]
# previne: membro quebrado entrando calado no ledger — o M2 da spec m3-federation-admin
# (Q_members_ci_gate): o validador existia desde o OP-1 (PR #697) mas só rodava por invocação
# manual; registro que depende de disciplina degrada (behavior-over-declaration). CORE-only por
# dado: o adotante não carrega docs/evolution/federation/members.yaml — ausência = silêncio.
# Validador ilegível/ausente com o dado presente = HARD fail-loud (P0 da REGRA 30).
check_members_registry() {
  local mf="${ONION_MEMBERS_FILE:-${REPO_ROOT}/docs/evolution/federation/members.yaml}"
  [ -f "${mf}" ] || return 0
  # Escopo por MARCADOR do registro real (1ª linha do vivo): sandboxes de OUTRAS famílias da
  # bancada fabricam members.yaml sintético e a 66 disparava dentro deles (medido 2026-09-01:
  # a mensagem citou o id da fixture e reprovou a família outbox). Trade-off declarado: remover
  # o marcador desliga o gate — evasão visível em diff; o CI de members segue como 2ª camada.
  grep -q "Registro de membros da co-evolução" "${mf}" || return 0
  # Core-only pelo PAPEL, não só pelo dado: quem carrega .claude/.onion-version é adotante (ou
  # sandbox de bancada que se declara adotante) — o registro da federação é responsabilidade do
  # CORE; fora dele, silêncio. Fecha o disparo dentro de sandboxes que APPENDAM fixtures ao
  # members real copiado (2ª rodada do mesmo incidente de 2026-09-01).
  [ -f "${REPO_ROOT}/.claude/.onion-version" ] && return 0
  local mv="${SCRIPT_DIR}/members-validate.sh"
  if [ ! -f "${mv}" ]; then
    violation "HARD" "${mf}" "REGRA 66: members.yaml presente mas members-validate.sh AUSENTE — a guarda não sabe cobrar; fail-loud, nunca conformidade por ausência"
    return 0
  fi
  local out rc=0
  out=$(bash "${mv}" "${mf}" 2>&1) || rc=$?
  if [ "${rc}" -ne 0 ]; then
    violation "HARD" "${mf}" "REGRA 66: registro da federação INVÁLIDO (members-validate rc=${rc}): $(printf '%s\n' "${out}" | grep -vF '⚠ aviso:' | tail -2 | tr '\n' ' ' | cut -c1-160)"
  fi
  # AVISOS do validador (2026-11-27, SAC-567: membro NOVO fora do prefixo do padrão de nomes) saem SOFT, um por linha
  local _w
  while IFS= read -r _w; do
    [ -n "${_w}" ] && violation "SOFT" "${mf}" "REGRA 66: ${_w#*⚠ aviso: }"
  done < <(printf '%s\n' "${out}" | grep -F '⚠ aviso:' || true)
}

check_radar_staleness
check_members_registry
check_kg_radar_integrity
check_kg_trace_resolve
check_review_artifact
check_kg_seal
check_kg_backlog
check_consumed_modes
check_harness_inventory_drift
check_testing_state_drift
check_identifier_language
check_doctrine_freshness
check_kg_born_marker
check_ladder_integrity
check_kb_vendored_links
check_kg_view_sync
check_site_graph_sync
check_projection_safety
check_federation_projection
check_migalhas_sync
check_site_no_private_deeplinks
check_vendored_surface_clean
check_vendored_surface_form
check_frontmatter_model_category
check_rules_registry_sync
check_onion_version_tracked
check_family_topology_sync
check_federation_outbox_membership
check_kg_narration_valid
check_backtick_path_refs
_par_bind     # definidas depois do _par_start
check_kg_yaml_validity
check_kg_census_parity
check_marketplace_root_sync
check_plugin_bare_path_ratchet

# REGRA 96 — Diretiva de contexto INJETADO não corta listagem em silêncio [HARD]
# previne: a projeção que o harness injeta é lida pela sessão COMO SE FOSSE o conjunto — não há
#   rolagem nem "ver mais". Um `| head -N` ali não é formatação: é uma afirmação implícita de
#   completude, e ela é falsa.
#   DANO CONSUMADO (2026-10-03, três sítios, um pago em afirmação falsa SELADA): `meta/forge.md`
#   injetava uma projeção que cortava 12 de 59 candidatos em silêncio; uma sessão leu a projeção,
#   não viu o `/meta:evolve` nela, e selou numa migalha que ele tinha "0 de 7 peças, ausente do
#   censo inteiro" — o `--tsv` dizia 2/7, com 37 candidatos ABAIXO dele. `onion-research/SKILL.md`
#   injetava 40 de 298 achados do corpus. `meta/kg.md` prometia "FILA COMPLETA / CORPUS INTEIRO"
#   antes de um `head -20` sobre ~312 abertos. Os três curados; o selo para guardar a CLASSE veio
#   em 2026-10-04, depois do passivo ser MEDIDO EM ZERO — guarda que nasce em zero não tolera
#   dívida: o próximo corte entra reprovando em vez de entrar num baseline.
#   Toda a lógica (e o teto declarado) vive em injected-cut-check.sh.
check_injected_cut_declares() {
  local helper="${SCRIPT_DIR}/injected-cut-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */lint-artifacts.sh|*/injected-cut-check.sh|*/.claude/commands/*|*/.claude/skills/*) : ;;
      *) return 0 ;;
    esac
  fi
  local line
  # ⚠️ UMA INVOCACAO SO, capturando saida E rc: a 1a versao do fail-loud rodava o helper DUAS
  #    vezes, e o segundo par (`--tsv >/dev/null 2>&1`) virou um MODO-SEM-TESTE pela REGRA 59
  #    (Modo que a producao consome e exercitado pela bancada) — o extrator leu `[--tsv e]`. Alem
  #    de contornar a regra, invocar duas vezes era trabalho dobrado. O fail-loud le o rc DESTA
  #    chamada, que e a mesma que a bancada exercita.
  local _out _hrc=0
  _out="$(bash "${helper}" "${REPO_ROOT}" --tsv 2>/dev/null)" || _hrc=$?
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-SOFT}" "${_path}" "REGRA 96 (Diretiva de contexto INJETADO não corta listagem em silêncio): ${_msg}"
  done <<< "${_out}"
  # o helper saiu >=2 ⇒ ele DECLAROU que nao pode julgar. Zero achados nao e conformidade.
  # ⚠️ A MENSAGEM NAO ESCREVE `bash <caminho> --tsv`, e a razao e medida: a REGRA 59 extrai pares
  #    (script, flags) de QUALQUER linha com `bash .../x.sh`, inclusive de dentro de uma STRING de
  #    mensagem — ela leu `--tsv' e leia` como as flags `[--tsv e]` e acusou MODO-SEM-TESTE sobre
  #    um par que nunca existiu. E a MESMA classe do falso positivo fatal da REGRA 96 descoberto
  #    hoje: documentacao indistinguivel de invocacao viva. Aqui o lado curavel e meu: a mensagem
  #    descreve o comando em vez de escreve-lo.
  if [ "${_hrc}" -ge 2 ]; then
    violation "HARD" ".claude/validation/injected-cut-check.sh" "o helper desta regra saiu ${_hrc} (fail-loud: nao pode julgar) e o dispatcher nao pode ler isso como conformidade — invoque o helper no modo que a producao usa e leia o stderr dele (o caminho e .claude/validation/injected-cut-check.sh)"
  fi
}
check_injected_cut_declares

# REGRA 97 — A auto-auditoria do framework tem GATILHO [SOFT]
# previne: o órgão de auto-evolução ficar parado sem ninguém ser avisado. DANO MEDIDO (2026-10-04):
#   o `/meta:evolve` estava há 66 dias sem rodar, e era o ÚNICO dos órgãos sem gatilho — o radar
#   tem a REGRA 65, o `/meta:dissect` tem censo de nível vencido, o `/meta:kg` tem a REGRA 67, e o
#   evolve nada, num repo chamado Onion Evolve. O corpus já media a causa com impact 5
#   (`C_TESE_AUTO_EVOLUCAO`): "estamos à frente no PRODUTO do laço e atrás no GATILHO dele".
#   Uma rodada anterior atribuiu os dias parados a outra causa e o refutador a derrubou por
#   não-sequitur: faltava o gatilho, não o barateamento.
# ⚠️ DUAS PERNAS, e a segunda é a que a idade sozinha não dá: (1) IDADE do relatório que o próprio
#   evolve produz; (2) DELTA POPULACIONAL desde ele, medido no GIT. Relatório de ontem com 30
#   artefatos novos está vencido na SUBSTÂNCIA, não no calendário. Nenhuma das duas lê um campo
#   digitado — é `behavior-over-declaration` aplicado ao gatilho, e corta o carimbo-sem-medição
#   pela raiz: não há `last_run:` para ficar desatualizado.
# Padrão da REGRA 62/65: a máquina DETECTA, o humano DISPARA. SOFT por desenho — auto-auditoria
#   vencida é aviso, não bloqueio de merge. Toda a lógica e o teto vivem em evolve-staleness-check.sh.
check_evolve_staleness() {
  local helper="${SCRIPT_DIR}/evolve-staleness-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      # as CINCO familias que a perna (2) vigia, nao tres: um PR que tocasse so .claude/hooks/ ou
      # .claude/validation/ nao re-disparava a regra (achado do Elenxo, FN-7).
      */lint-artifacts.sh|*/evolve-staleness-check.sh|*/docs/analysis/*|*/.claude/commands/*|*/.claude/agents/*|*/.claude/skills/*|*/.claude/hooks/*|*/.claude/validation/*) : ;;
      *) return 0 ;;
    esac
  fi
  # ⚠️ UMA INVOCACAO SO, capturando saida E rc: a 1a versao do fail-loud rodava o helper DUAS
  #    vezes, e o segundo par (`--tsv >/dev/null 2>&1`) virou um MODO-SEM-TESTE pela REGRA 59
  #    (Modo que a producao consome e exercitado pela bancada) — o extrator leu `[--tsv e]`. Alem
  #    de contornar a regra, invocar duas vezes era trabalho dobrado. O fail-loud le o rc DESTA
  #    chamada, que e a mesma que a bancada exercita.
  local _out _hrc=0
  _out="$(bash "${helper}" "${REPO_ROOT}" --tsv 2>/dev/null)" || _hrc=$?
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-SOFT}" "${_path}" "REGRA 97 (A auto-auditoria do framework tem GATILHO): ${_msg}"
  done <<< "${_out}"
  # o helper saiu >=2 ⇒ ele DECLAROU que nao pode julgar. Zero achados nao e conformidade.
  if [ "${_hrc}" -ge 2 ]; then
    violation "HARD" ".claude/validation/evolve-staleness-check.sh" "o helper desta regra saiu ${_hrc} (fail-loud: nao pode julgar) e o dispatcher nao pode ler isso como conformidade — invoque o helper no modo que a producao usa e leia o stderr dele (o caminho e .claude/validation/evolve-staleness-check.sh)"
  fi
}
check_evolve_staleness

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 98 — Diretiva de injeção escrita como CITAÇÃO não pode estar VIVA [HARD]
# previne: exemplo de documentação que o harness lê como diretiva e EXECUTA a cada invocação do comando.
#   DANO CONSUMADO (2026-10-04, rodada do /meta:evolve): o /meta:create-skill EXECUTAVA git diff
#   a cada invocação, porque dois exemplos de documentação (crase dupla; bloco cercado) casam as
#   regex do harness 2.1.289 — que NÃO pula bloco cercado e NÃO mascara crase dupla. Era a 2ª
#   instância no dia (o /meta:forge-guard nasceu morto na carga pelo mesmo mecanismo). A REGRA 96
#   chamava exatamente essas formas de "citadas"; esta regra simula a leitura do harness e acusa
#   onde as duas leituras divergem. Passivo medido em ZERO após a leva 1: nasce sem catraca.
#   Toda a lógica (e o teto declarado) vive em cited-directive-check.sh.
check_cited_directive_live() {
  local helper="${SCRIPT_DIR}/cited-directive-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */lint-artifacts.sh|*/cited-directive-check.sh|*/.claude/commands/*|*/.claude/skills/*|*/plugins/*) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0
  _out="$(bash "${helper}" "${REPO_ROOT}" --tsv 2>/dev/null)" || _hrc=$?
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-SOFT}" "${_path}" "REGRA 98 (Diretiva de injeção escrita como CITAÇÃO não pode estar VIVA): ${_msg}"
  done <<< "${_out}"
  # helper >=2 ⇒ declarou que NAO pode julgar; zero achados nao e conformidade. A mensagem
  # DESCREVE o comando em vez de escreve-lo (REGRA 59 le string de mensagem como invocacao).
  # ⚠️ rc!=0 SEM nenhuma linha TSV também é "não pude julgar" (F6 do Elenxo): o helper que morre sob
  #    `set -e` sai 1 calado, e o rc=1 legítimo SEMPRE traz linha. Escalar só rc>=2 aprovava a queda.
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" ".claude/validation/cited-directive-check.sh" "o helper desta regra saiu ${_hrc} (fail-loud: nao pode julgar) — invoque o helper no modo que a producao usa e leia o stderr dele (o caminho e .claude/validation/cited-directive-check.sh)"
  fi
}
check_cited_directive_live

# ────────────────────────────────────────────────────────
# REGRA 120 — Registro da federação e diário sem dado de máquina no repo público [HARD]
# previne: IP público, host da VPS ou arquivo de chave voltando ao `members.yaml` ou ao diário, inclusive em comentário. Só julga a fonte.
#   DANO MEDIDO (2026-11-09): com o repo público, o registro trazia host, dois IPs e o nome da chave SSH, e 4 entradas
#   do diário repetiam os dados. A classe mora em public-machine-data-check.sh; a forma do host, em machine_path.py.
check_public_machine_data() {
  local helper="${SCRIPT_DIR}/public-machine-data-check.sh"
  local _R="REGRA 120 (Registro da federação e diário sem dado de máquina no repo público)"
  if [ ! -f "${helper}" ]; then
    # na fonte com registro, guarda ausente é guarda morta; porta e adotante podem não recebê-la
    if [ "$(_role)" = "source" ] && [ -f "${REPO_ROOT}/docs/evolution/federation/members.yaml" ]; then
      violation "HARD" "${helper}" "${_R}: a guarda sumiu da fonte"
    fi
    return 0
  fi
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */members.yaml|*/.claude/diary/*.md|*/outbox/diary/*.md|*/public-machine-data-check.sh|*/utils/kg/machine_path.py|*/lint-artifacts.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path#./}" "${_R}: [${_code}] ${_msg}"
  done <<< "${_out}"
  # helper >=2 ou rc!=0 sem linha: não julgou, e isso nunca é aprovação.
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/public-machine-data-check.sh" "${_R}: a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null))"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_public_machine_data

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 99 — Nó de .kg.yaml sem caminho de máquina, julgado pela classe [HARD + SOFT]
# previne: caminho de máquina voltando ao corpus depois de a migração de provenance tirá-lo (com catraca).
#   DANO MEDIDO (SAC-103): as ondas O4 a O7 da migração de provenance (SAC-73, 2026-10-09/10) tiraram do
#   corpus o caminho de máquina — 247 ocorrências em 180 nós no corpus de 2026-10-08, medidas pela classe
#   desta regra — e nada impedia que ele voltasse. A régua das ondas era uma LISTA de diretórios, que errou
#   pelo vocabulário dos dois lados. A classe e as isenções seladas (P3, P4, A4, A6) moram em
#   .claude/utils/kg/machine_path.py; a catraca, em kg-machine-path-check.sh (passivo hoje: ZERO; 3 nós
#   isentos por x_path_is_content). O kg-contract-check.sh cobra o mesmo no grafo NOVO, antes do commit.
check_kg_machine_path() {
  local helper="${SCRIPT_DIR}/kg-machine-path-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*/kg-machine-path-check.sh|*/kg-machine-path-baseline.txt|*/utils/kg/machine_path.py|*/lint-artifacts.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    case "${_path}" in /*) : ;; *) _path="${REPO_ROOT}/${_path#./}" ;; esac
    violation "${_sev:-SOFT}" "${_path}" "REGRA 99 (Nó de .kg.yaml sem caminho de máquina, julgado pela classe): [${_code}] ${_msg}"
  done <<< "${_out}"
  # helper >=2 ⇒ declarou que NAO pode julgar; rc!=0 sem linha também (morte calada). Nunca aprovação.
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/kg-machine-path-check.sh" "REGRA 99 (Nó de .kg.yaml sem caminho de máquina, julgado pela classe): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — o corpus não foi verificado; isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
_par_bind
check_kg_machine_path

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 100 — Superfície que viaja não cita ops/ como se o destinatário o tivesse [HARD + SOFT]
# previne: porta/adotante recebendo instrução que aponta para ops/, que não viaja (com catraca).
#   DANO MEDIDO (SAC-86, 2026-10-09, materialização do onion-standalone no pin 947e69ce): a lente
#   kg-grammar.md afirmava ao adotante que o `ops/pr-merge-verified.sh` (core-only) recusa o rebase —
#   e `ops/` não viaja para porta nem adotante. A classe já estava publicada no pretooluse-merge-gate.sh
#   e na onion-orchestration/SKILL.md, e nenhuma guarda via. A citação nova num arquivo que viaja é HARD
#   até se declarar: marcador `(core-only)` na linha, teste de presença na linha, ou arquivo que se
#   declara Core-only no frontmatter. Passivo no baseline = SOFT; baseline só encolhe. Lógica em
#   ops-citation-travel-check.sh; baseline em ops-citation-travel-baseline.txt.
check_ops_citation_travel() {
  local helper="${SCRIPT_DIR}/ops-citation-travel-check.sh"
  [ -f "${helper}" ] || return 0
  [ "${IS_DERIVED}" -eq 1 ] && return 0   # no adotante/porta não há ops/ a citar nem baseline a cobrar
  if [ -n "${ONLY_PATH}" ]; then          # --only: só quando o arquivo está numa raiz que viaja (ou é a própria guarda)
    case "${ONLY_PATH}" in
      */ops-citation-travel-*) : ;;
      */fixtures/*) return 0 ;;
      "${REPO_ROOT}"/.claude/*|"${REPO_ROOT}"/docs/meta-specs/*|"${REPO_ROOT}"/docs/knowledge-base/*|"${REPO_ROOT}"/docs/sdaal/*) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err passivo=0
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    if [ "${_code}" = "PASSIVO" ]; then passivo=$(( passivo + 1 )); continue; fi
    violation "${_sev:-SOFT}" "${REPO_ROOT}/${_path#./}" "REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${passivo}" -gt 0 ]; then
    violation "SOFT" "${REPO_ROOT}/.claude/validation/ops-citation-travel-baseline.txt" \
      "REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse): [PASSIVO] ${passivo} citação(ões) tolerada(s) pelo baseline — a saúde é este número DIMINUINDO (detalhe: bash .claude/validation/ops-citation-travel-check.sh)"
  fi
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/ops-citation-travel-check.sh" "REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_ops_citation_travel

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 101 — Veto PreToolUse por exit 2 declara onFailure: block [HARD + SOFT]
# previne: veto que falha ABERTO quando o hook nem roda (script ausente sai 127 e a ação passa).
#   DANO MEDIDO (SAC-83, 2026-10-11, Claude Code 2.1.296, `claude -p` em sandbox): PreToolUse com script
#   ausente saiu 127 e a ação RODOU; com `"onFailure": "block"` a mesma falha barrou. Os 3 vetos do core
#   (env-guard, protect-main, merge-gate) falhavam ABERTO quando o hook nem rodava. Aviso (sem exit 2)
#   não é cobrado; aviso COM block é SOFT. Lógica em veto-onfailure-check.sh.
check_veto_onfailure() {
  local helper="${SCRIPT_DIR}/veto-onfailure-check.sh"
  local st="${ONION_SETTINGS_JSON:-${REPO_ROOT}/.claude/settings.json}"
  [ -f "${helper}" ] && [ -f "${st}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${st}"|*/veto-onfailure-check.sh|"${REPO_ROOT}"/.claude/hooks/*) : ;; *) return 0 ;; esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    violation "${_sev:-SOFT}" "${st}" "REGRA 101 (Veto PreToolUse por exit 2 declara onFailure: block): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "HARD" "${helper}" "REGRA 101 (Veto PreToolUse por exit 2 declara onFailure: block): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_veto_onfailure

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 118 — Veto de repo alheio do adotante registrado e com lista [HARD + SOFT]
# previne: no adotante, a escrita em repo alheio (git -C <core> commit, Write no core) passar sem veto
#   DEFEITO MEDIDO (2026-11-05, grafo guard-adopter-vetoes-2026-11): a curadoria rodou 31 formas de ato com os 5
#   hooks e o cwd no repo dela, e 27 passaram; nenhum veto tinha Write ou Edit no matcher. O pretooluse-adopter-
#   guard.sh fecha isso; esta regra cobra o REGISTRO dele (Bash, Write e Edit, com onFailure block) e, no adotante
#   carimbado, a LISTA de repos (sem ela o veto cala para tudo). HARD só no core (o registro é do settings que
#   viaja); no derivado tudo é SOFT. Lógica e teto em adopter-veto-check.sh; "não pôde julgar" (rc 2) sai SOFT.
check_adopter_veto() {
  local helper="${SCRIPT_DIR}/adopter-veto-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${REPO_ROOT}/.claude/settings.json"|"${REPO_ROOT}/.claude/adopter-guard.tsv"|*/adopter-veto-check.sh|"${REPO_ROOT}"/.claude/hooks/*) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 118 (Veto de repo alheio do adotante registrado e com lista)"
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    [ "$(_role)" = "source" ] || _sev="SOFT"
    violation "${_sev:-SOFT}" "${REPO_ROOT}/${_path%%:*}" "${_R}: [${_code}] ${_path}: ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "SOFT" "${helper}" "${_R}: [NAO-VERIFICADO] a guarda não pôde julgar (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_adopter_veto

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 103 — Adapter do task-manager declara todas as capacidades da interface, com fonte [HARD]
# previne: capacidade declarada que o adapter não exerce, e célula "medida" sem fonte nenhuma.
#   DANO MEDIDO (SAC-63, 2026-10-11, depois da Onda 1 de primárias, PR #1027): o CLAUDE.md prescrevia
#   "Bulk-first" pelo `/issue/bulk` do Jira e nenhum adapter implementava lote (o jira.md dizia "não
#   usado aqui"); a interface publicava o mapa de prioridade do Zoho "da UI, não medido" no mesmo
#   formato das colunas medidas. Cada `adapters/<p>.capabilities.tsv` declara as capacidades do bloco
#   `<!-- capabilities:begin/end -->` de interface.md (required|optional, implemented|not_implemented|
#   unverified, api_version, fonte) e a guarda confere conjunto, enum, fonte que resolve e superfície
#   presente/ausente no adapter. Lógica e teto em task-manager-capabilities-check.sh. Roda também no
#   derivado (o task-manager viaja); lá a ref kg: cujo grafo não viajou não é conferida.
check_task_manager_capabilities() {
  local helper="${SCRIPT_DIR}/task-manager-capabilities-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then          # --only: só quando o arquivo é do task-manager (ou a própria guarda)
    case "${ONLY_PATH}" in
      */fixtures/*) return 0 ;;
      */utils/task-manager/*|*/task-manager-capabilities-check.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path#./}" "REGRA 103 (Adapter do task-manager declara todas as capacidades da interface, com fonte): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/task-manager-capabilities-check.sh" "REGRA 103 (Adapter do task-manager declara todas as capacidades da interface, com fonte): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_task_manager_capabilities

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 104 — Executável do adapter e declaração de capacidades listam os mesmos verbos [HARD]
# previne: executável do task-manager que exerce verbo declarado not_implemented (ou não declarado), e medição adapter: que nenhum executável roda.
#   DANO MEDIDO (SAC-65, 2026-10-11): nasceu o 1º executável (adapters/linear.py, chamado por tm.sh), e com
#   ele duas fontes da mesma verdade — a lista de `--capabilities` e o tsv. No 1º estado da branch o
#   executável implementava 12 verbos que o tsv declarava `unverified`, e o `comment.list` estava
#   `implemented` sem nada que o executasse; o precedente da classe é o "Bulk-first" do CLAUDE.md (SAC-63).
#   A guarda roda `<exe> --capabilities` com ambiente LIMPO (sem chave, sem rede) e cobra: verbo listado
#   declarado ≠ not_implemented; `implemented` com fonte adapter: presente na lista; executável sem tsv ou
#   mudo reprova. Lógica e teto em task-manager-executable-check.sh.
check_task_manager_executable() {
  local helper="${SCRIPT_DIR}/task-manager-executable-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */fixtures/*) return 0 ;;
      */utils/task-manager/*|*/task-manager-executable-check.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path#./}" "REGRA 104 (Executável do adapter e declaração de capacidades listam os mesmos verbos): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/task-manager-executable-check.sh" "REGRA 104 (Executável do adapter e declaração de capacidades listam os mesmos verbos): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_task_manager_executable

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 105 — Script rastreado não chama a API do provedor de task manager por fora do adapter [HARD]
# previne: o cliente do provedor reescrito fora do adapter (o script avulso da sessão promovido a ops/), que contorna o tm.sh e a declaração de capacidades.
#   DANO MEDIDO (SAC-75, 2026-10-12): 147 comandos Bash únicos das sessões tocaram host de provedor entre
#   2026-09-23 e 2026-10-12 (~130 com cliente HTTP), e um deles DEPOIS do tm.sh existir (2026-10-12T03:21,
#   `python3 - <<'EOF'` com urllib direto no Linear). O veto da sessão é o hook pretooluse-direct-provider-api.sh;
#   esta regra é a metade do ARQUIVO RASTREADO, que o hook não lê (código de fora do adapter com URL `//<host>` de
#   provider-hosts.tsv + idioma de rede). Markdown não é julgado: documentar ≠ chamar. Passivo medido na forja:
#   ZERO, por isso nasce HARD e sem catraca. No derivado (IS_DERIVED) não roda: lá o produto do adotante pode
#   integrar com o provedor. Lógica e teto em direct-provider-api-check.sh.
check_direct_provider_api() {
  local helper="${SCRIPT_DIR}/direct-provider-api-check.sh"
  [ -f "${helper}" ] || return 0
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */fixtures/*|*.md) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    if [ -n "${ONLY_PATH}" ] && [ "${_code}" = "chamada-direta" ]; then
      case "${ONLY_PATH}" in "${REPO_ROOT}/${_path%:*}"|"${_path%:*}"|*/"${_path%:*}") : ;; *) continue ;; esac
    fi
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path%:*}" "REGRA 105 (Script rastreado não chama a API do provedor de task manager por fora do adapter): [${_code}] ${_path##*:}: ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/direct-provider-api-check.sh" "REGRA 105 (Script rastreado não chama a API do provedor de task manager por fora do adapter): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_direct_provider_api

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 106 — Superfície que viaja passa pela varredura de vazamento da publicação [HARD + SOFT]
# previne: id de adotante com prefixo onion- ou caminho de máquina entrando por PR verde e só sendo barrado no fim, pelo motor de publicação das portas.
#   DANO MEDIDO (2026-10-13, duas vezes na mesma noite): o ensaio de `/meta:publish --all` (core-only) reprovou três
#   portas no passo (5a) do motor ("VAZAMENTO no bundle — a porta é PÚBLICA") por duas classes que
#   entraram por PRs mergeados com o lint verde: caminho de máquina em comentários e fixtures que viajam
#   (8 ocorrências, curado no #1096) e o id do repo privado de um adotante com prefixo `onion-` em 23
#   comentários de sinal de campo (curado no #1097). A REGRA 36 (Superfície VENDORIZADA sem nome
#   comercial de cliente) ignora o prefixo `onion-` por desenho, e nada no lint varria caminho de máquina
#   nas raízes que viajam. Esta regra roda o MESMO código do (5a), extraído para door-leak-scan.sh, nas
#   raízes do `vendor-manifest.sh --emit-scrub-roots`, com as famílias que a REGRA 36 não cobre (`word`:
#   id `onion-*` de adotante; `home`: conta real). A família `sub` do (5a) fica com a REGRA 36, que no
#   core varre um SUPERCONJUNTO dela (ids de todo kind, mais os nomes); a paridade é caso de bancada.
#   Só na FONTE: em adotante, hub e porta o registro é o vendorizado do core e acusaria o dono pelo
#   próprio nome (a mesma circularidade que isenta a folha na REGRA 36); a porta é varrida pelo motor
#   na publicação. Registro ausente na fonte = SOFT NAO-VERIFICADO (a família `home` ainda roda).
check_door_leak_scan() {
  local helper="${SCRIPT_DIR}/door-leak-scan.sh"
  [ -f "${helper}" ] || return 0
  { [ "${IS_DERIVED}" -eq 1 ] || [ "$(_role)" != "source" ]; } && return 0   # só a FONTE julga (adotante, hub e porta não)
  local _R="REGRA 106 (Superfície que viaja passa pela varredura de vazamento da publicação)"
  local _vm="${REPO_ROOT}/.claude/utils/adopt/vendor-manifest.sh" roots=() targets=() r
  [ -f "${_vm}" ] && while IFS= read -r r; do [ -n "${r}" ] && roots+=("${r}"); done < <(bash "${_vm}" --repo "${REPO_ROOT}" --emit-scrub-roots 2>/dev/null || true)
  # manifesto mudo: a REGRA 36 já o acusa HARD pelo nome; repetir aqui só dobraria a contagem
  [ "${#roots[@]}" -gt 0 ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    local under=0
    for r in "${roots[@]}"; do case "${ONLY_PATH}" in "${REPO_ROOT}/${r}"/*) under=1 ;; esac; done
    [ "${under}" = "1" ] || return 0
    targets=("${ONLY_PATH}")
  else
    for r in "${roots[@]}"; do [ -e "${REPO_ROOT}/${r}" ] && targets+=("${REPO_ROOT}/${r}"); done   # SÓ o que viaja: docs/evolution e docs/analysis são core-only
  fi
  [ "${#targets[@]}" -gt 0 ] || return 0
  local members="${REPO_ROOT}/docs/evolution/federation/members.yaml" _fam="word,home" _margs=()
  if [ -r "${members}" ]; then
    _margs=(--members "${members}")
  else
    _fam="home"
    [ -z "${ONLY_PATH}" ] && violation "SOFT" "${members}" "${_R}: [NAO-VERIFICADO] registro da federação ausente na fonte — os ids onion-* de adotante NÃO foram varridos; só o caminho de máquina"
  fi
  local _out _hrc=0 _err _f _n _d _fam_l
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${_margs[@]}" --families "${_fam}" -- "${targets[@]}" 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  # um HARD por (família, arquivo, id), com as linhas: 9 achados num arquivo são UM conserto
  while IFS=$'\t' read -r _fam_l _f _d _n; do
    [ -n "${_f:-}" ] || continue
    if [ "${_fam_l}" = "word" ]; then
      violation "HARD" "${_f}" "${_R}: [id-onion] linha(s) ${_n}: id de adotante '${_d}' na superfície que viaja — é o nome de um repo de adotante, e a porta pública o barraria no (5a); generalize (\"um adotante de campo\"). Porte e porta (kind port/door) não contam"
    else
      violation "HARD" "${_f}" "${_R}: [caminho-de-maquina] linha(s) ${_n}: caminho sob a home de uma conta REAL desta máquina ou do registro (a conta não é impressa: o log do CI é público) — use \$HOME, um caminho relativo ou /home/<user>/ (a linha está acima; a varredura é a do door-leak-scan.sh, família home)"
    fi
  done < <(printf '%s\n' "${_out}" | awk -F'\t' 'NF>=4 { k=$1 FS $2 FS ($1=="word" ? $4 : "-"); if (!(k in n)) ord[++c]=k
                                                         n[k]=(k in n) ? n[k] "," $3 : $3 }
                                                END { for (i=1;i<=c;i++) print ord[i] "\t" n[ord[i]] }')
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${helper}" "${_R}: a varredura NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — a superfície que viaja não foi verificada; isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_door_leak_scan

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 107 — Adapter SDAAL declara onde o seu contrato é cobrado [HARD + SOFT]
# previne: adapter em prosa cujo contrato só vale se a sessão lembrar — nenhum executável, hook ou validador o cobra.
#   DANO MEDIDO (SAC-142, 2026-10-15, decisão do maestro D_COBRAR_NA_SAIDA_E_NO_TRANSPORTE): das 5 raízes SDAAL só o
#   task-manager declarava contrato legível por máquina; o forge não cobrava a criação de PR, e trust e
#   de-identification não tinham cobrança nenhuma no ponto de uso. Cada raiz declara, no irmão
#   .claude/utils/<r>/enforcement.tsv, a forma de cobrança de cada adapter (exe | hook | validator | none com gatilho); raízes e
#   adapters são DERIVADOS do filesystem (interface.md + adapters/*.md, auxiliar marcado), nunca uma lista digitada.
#   O passivo de none: sai SOFT. Lógica e teto em adapter-enforcement-check.sh. Roda também no derivado (os utils
#   viajam); lá, hook não registrado e validador fora do lint descem a SOFT.
check_adapter_enforcement() {
  local helper="${SCRIPT_DIR}/adapter-enforcement-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */fixtures/*) return 0 ;;
      */utils/*/enforcement.tsv|*/utils/*/adapters/*|*/adapter-enforcement-check.sh|*/settings.json) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path#./}" "REGRA 107 (Adapter SDAAL declara onde o seu contrato é cobrado): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/adapter-enforcement-check.sh" "REGRA 107 (Adapter SDAAL declara onde o seu contrato é cobrado): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_adapter_enforcement

# ===========================================================================
# REGRA 102 — Chave de frontmatter de agente pertence à allowlist (oficiais + as da casa) [HARD + SOFT]
# previne: typo de chave de agente (`tool:` no lugar de `tools:`, `modle:`) que o Claude Code ignora em silêncio
#   (com `tool:`, o agente perde a restrição de ferramentas e herda todas as da sessão, sem erro em lugar nenhum)
#   DANO MEDIDO (SAC-106, radar E3 r9, 2026-10-11): nenhuma das regras de frontmatter (1, 3, 12, 17, 23) cobrava
#   chave desconhecida; os 51 agentes usavam 11 chaves fora da tabela oficial em 344 ocorrências, e o --debug da
#   2.1.296, que nomeia campo não reconhecido, não separava o typo real dessas chaves da casa. A SSOT é
#   agent-frontmatter-keys.tsv (oficiais da doc + as da casa, cada uma com quem a lê); o juiz, em
#   agent-frontmatter-keys-check.sh. Passivo medido na forja: ZERO, por isso nasce HARD e sem catraca. No
#   adotante/porta (IS_DERIVED) sai SOFT: lá o agente pode ser autoria do adotante, com chave própria legítima.
# ===========================================================================
check_agent_frontmatter_keys() {
  local helper="${SCRIPT_DIR}/agent-frontmatter-keys-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */agents/*.md|*/agent-frontmatter-keys*|*/lint-artifacts.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err _flag=""
  [ "${IS_DERIVED}" -eq 1 ] && _flag="--derived"
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --tsv ${_flag} 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    if [ "${_sev}" = "HARD" ]; then
      violation "HARD" "${REPO_ROOT}/${_path#./}" "[${_code}] ${_msg}"
    else
      violation "SOFT" "${REPO_ROOT}/${_path#./}" "[${_code}] ${_msg}"
    fi
  done <<< "${_out}"
  # helper >=2 ⇒ declarou que NAO pode julgar; rc!=0 sem linha também (morte calada). Nunca aprovação.
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/agent-frontmatter-keys-check.sh" "a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — as chaves de frontmatter dos agentes não foram verificadas; isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_agent_frontmatter_keys

# ===========================================================================
# REGRA 108 — Pin do grafo de adoção concorda com o carimbo [HARD + SOFT]
# previne: o grafo que o warm-up manda ler PRIMEIRO mentir sobre a versão do Onion instalada
#   O nó ONION_INSTALLED da semente do KG (docs/onion/graph/onion-adoption.kg.yaml) diz o pin instalado; o
#   `.claude/.onion-version` diz o mesmo fato. O --update re-carimbava só o segundo, e carimbar o primeiro
#   era passo à mão fora do procedimento (SAC-149, 2026-10-15: 2ª ocorrência medida no mesmo adotante).
#   A cura é de ESCRITOR ÚNICO — o write-stamp.sh chama utils/kg/stamp-adoption-graph-pin.sh ao fim de todo
#   carimbo de adoção — e esta é a catraca: divergência é HARD. Pin ilegível (nó sem x_pin e label editado
#   pelo dono, sem "pin `<sha>`") é SOFT nomeado, nunca verde. Sem a semente (o core, a porta, o adotante
#   que nunca a recebeu) não há objeto: nada a julgar.
# ===========================================================================
check_adoption_graph_pin() {
  [ -f "${REPO_ROOT}/docs/onion/graph/onion-adoption.kg.yaml" ] || return 0
  [ -f "${REPO_ROOT}/.claude/.onion-version" ] || return 0
  local h="${REPO_ROOT}/.claude/utils/kg/stamp-adoption-graph-pin.sh" out rc=0
  if [ ! -f "${h}" ]; then
    violation "SOFT" "docs/onion/graph/onion-adoption.kg.yaml" "a guarda não pôde julgar: .claude/utils/kg/stamp-adoption-graph-pin.sh ausente — o pin do grafo de adoção NÃO foi comparado com o carimbo"
    return 0
  fi
  out="$(bash "${h}" "${REPO_ROOT}" --check 2>&1)" || rc=$?
  case "${rc}" in
    0) : ;;
    # se o escritor RECUSAR (rc 4: label ou narrative que ele não sabe refazer), re-rodá-lo recusa de novo; a mensagem diz
    # o conserto à mão em vez de mandar o operador num laço (revisão adversarial do write-stamp, 2026-11-04, achado 8)
    1) violation "HARD" "docs/onion/graph/onion-adoption.kg.yaml" "${out#stamp-adoption-graph-pin: } — re-carimbe pelo escritor do pin: bash .claude/utils/kg/stamp-adoption-graph-pin.sh . (se ele sair rc 4, RECUSADO, conserte à mão o label do ONION_INSTALLED como a mensagem dele pede e rode de novo)" ;;
    3) violation "SOFT" "docs/onion/graph/onion-adoption.kg.yaml" "${out#stamp-adoption-graph-pin: } — grave o x_pin com bash .claude/utils/kg/stamp-adoption-graph-pin.sh ." ;;
    *) violation "SOFT" "docs/onion/graph/onion-adoption.kg.yaml" "a guarda não pôde julgar (rc=${rc}): ${out:0:200}" ;;
  esac
  return 0
}
check_adoption_graph_pin

# ===========================================================================
# REGRA 109 — CLAUDE.md não cresce sem tirar o equivalente ou citar um nó [HARD + SOFT]
# previne: o arquivo que carrega em TODA sessão e compactação engordar sem ninguém decidir
# aplica-se: source
#   A PORTA tem CLAUDE.md próprio e curto, e a standalone tem IS_DERIVED=0: o teto é o número do CLAUDE.md do
#   core, e o nó citado num `raise:` mora num grafo que não viaja. Medido em 2026-11-05: toda subida legítima do
#   teto reprovava o lint da porta na publicação seguinte.
#   DANO MEDIDO (2026-10-19): o CLAUDE.md do core foi de 17.041 B (2026-09-03) para 25.918 B (+52%) em ~20
#   commits, depois do selo de 2026-09-25 que mandava medir antes de podar (D_PODA_INSTRUCTION_BLOAT_CLAUDE_MD_E_SKILLS);
#   decisão do maestro de 2026-10-19: D_PODA_CATRACA_E_L2_DIRIGIDO_1019. Passar do `ceiling:` do baseline é HARD;
#   subir o teto contra a integração sem `raise:` que cite nó existente é HARD; folga > 512 B é SOFT (trave o ganho).
#   Lógica em claude-md-size-check.sh; baseline em claude-md-size-ceiling.txt. Sem baseline, sem objeto.
# ===========================================================================
check_claude_md_size() {
  _na_for_role && return 0
  local helper="${SCRIPT_DIR}/claude-md-size-check.sh"
  [ -f "${helper}" ] || return 0
  [ "${IS_DERIVED}" -eq 1 ] && return 0   # adotante/porta: o CLAUDE.md é do projeto dele, e o baseline não viaja
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}/CLAUDE.md"|*/claude-md-size-*) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-SOFT}" "${REPO_ROOT}/${_path#./}" "REGRA 109 (CLAUDE.md não cresce sem tirar o equivalente ou citar um nó): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/claude-md-size-check.sh" "REGRA 109 (CLAUDE.md não cresce sem tirar o equivalente ou citar um nó): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_claude_md_size

# ===========================================================================
# REGRA 110 — Índice da KB conta o que o disco tem [HARD no core · SOFT no derivado]
# previne: o índice de docs/knowledge-base declarar uma contagem e listar outra, com arquivos fora dele
#   DANO MEDIDO (2026-10-19, sinal de campo de um hub adotante no --update): "Conceitos Fundamentais (42)",
#   44 entradas, 53 arquivos em concepts/ — o único conflito do merge do update. No core, no mesmo dia: 35
#   arquivos de conteúdo fora do índice e a pasta decisions/ sem seção. O /docs:build-index manda contar no
#   scan; a prosa não impede o esquecimento, e nenhuma guarda comparava. Seção `## … (N)`, estatísticas e a
#   árvore da estrutura são conferidas contra o disco, e cada arquivo de conteúdo tem de ter entrada.
#   Lógica em kb-index-check.sh. No derivado é SOFT: a KB vendorizada pode ganhar KB local, e o índice é do core.
# ===========================================================================
check_kb_index_counts() {
  local helper="${SCRIPT_DIR}/kb-index-check.sh"
  [ -f "${helper}" ] || return 0
  [ -f "${REPO_ROOT}/docs/knowledge-base/index.md" ] || return 0
  # GATE POR RELEVÂNCIA sob --only: a pergunta é sobre o ÍNDICE, então só o índice (e a própria guarda) a
  # disparam. CI do #1222 (2026-10-20): a bancada lintava uma KB plantada com --only (o caso r22-kb-links, que
  # pergunta sobre LINKS daquele arquivo) e a REGRA 110 acusava o índice por não listá-la — uma resposta a outra
  # pergunta. O lint completo (CI, pr-finalize) segue julgando o índice contra os arquivos RASTREADOS.
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      "${REPO_ROOT}"/docs/knowledge-base/index.md|*/kb-index-check.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err _flag=""
  [ "${IS_DERIVED}" -eq 1 ] && _flag="--derived"
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv ${_flag} 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-SOFT}" "${REPO_ROOT}/${_path}" "REGRA 110 (Índice da KB conta o que o disco tem): [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "HARD" "${helper}" "REGRA 110 (Índice da KB conta o que o disco tem): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_kb_index_counts

# ===========================================================================
# REGRA 111 — Grafo do design-context: locator de token e ligação do brief [SOFT]
# previne: o grafo do design-context citar um token que sumiu do JSON, ou o brief nascer sem ligação ao business-context
#   DEFEITO MEDIDO (2026-10-27, laboratório da emenda F do estudo de setup de design da curadoria, um repo git
#   por caso): o gate do contrato KG-SSOT pega a ligação QUEBRADA (integrity.dangling-external) e o arquivo
#   de tokens que some (integrity.trace-target-missing) — por isso a integridade das ligações NÃO ganhou regra
#   aqui. Sobraram dois buracos que só a vertical vê: o token citado só pelo grafo que some de dentro do JSON
#   (kg_validate 0, kg_trace 0, lint de tokens 0) e o locator que aponta um GRUPO; e o brief SEM ligação
#   nenhuma, que qualquer aresta interna tirava de órfão. A deriva do mesmo tipo medida pelo kg-ssot nos
#   contextos dele: 2 de 6 ids citados no design-context não resolviam.
#   1º CICLO = SOFT em todo papel: os briefs dos adotantes ainda não migraram para grafo, e o achado
#   SEM-GRAFO é o aviso dessa migração. Sobe para HARD (`--strict`) quando os dois adotantes migrarem.
#   rc 2 do helper é "não pude julgar" e sai SOFT nomeado — nunca verde calado.
#   Lógica em design-context-check.sh + .py. DESDE A kg-ssot 4.35.0 (2026-10-27) o token que some do JSON é
#   da REGRA 55 (o kg_trace check segue o locator em JSON Pointer, integrity.trace-locator-missing); aqui
#   ficou só o que é de design: o destino ser token DTCG ($value), a forma do locator numa fonte de tokens,
#   o arquivo .tokens que o produto não lê e a regra do brief.
# ===========================================================================
check_design_context_graph() {
  local helper="${SCRIPT_DIR}/design-context-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *design-context*|*/business-context/*.kg.yaml|*.tokens.json) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  if [ "${_hrc}" -ge 2 ] 2>/dev/null; then
    violation "SOFT" "${helper}" "REGRA 111 (Grafo do design-context: locator de token e ligação do brief): a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
    [ "${_err}" = /dev/null ] || rm -f "${_err}"
    return 0
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    violation "${_sev:-SOFT}" "${REPO_ROOT}/${_path}" "REGRA 111 (Grafo do design-context: locator de token e ligação do brief): [${_code}] ${_msg}"
  done <<< "${_out}"
  return 0
}
check_design_context_graph

# ===========================================================================
# REGRA 112 — Página com projection_of cita ids que existem nos grafos dela [HARD + SOFT]
# previne: a página de contexto que se declara projeção de grafos citar um id de nó que não existe mais
#   DERIVA MEDIDA (2026-10-27): o kg-ssot mediu nos contextos dele 2 de 6 ids citados no design-context sem
#   resolver, e promoveu o checador ao produto na 4.35.0 (`kg_trace.py projection`, `kg-ssot.projection/1`).
#   No core, a 1ª medida, sobre o piloto do design (docs/design-context/brief.md, #1409), achou os 2 ids do
#   business-context em `elsewhere`: o brief os cita e o projection_of não listava aquele grafo (curado).
#   QUEM JULGA É O PRODUTO; o kg-projection.sh lê o rc e o JSON, nunca a prosa, e traduz para o TSV:
#   HARD o id que não existe (integrity.projection-id-missing) e o grafo do projection_of não lido;
#   SOFT a página sem nenhum id entre crases (`uncited`), o id em outro grafo, o grafo de outro repo não lido
#   e o par --with sem clone ([PAR-SEM-CLONE]); o não fixado é HARD no core (--strict). No derivado, tudo SOFT no 1º ciclo, como a REGRA 111. rc 2 do helper (vendor anterior à
#   4.35.0 com página para julgar, entrada quebrada, rc e JSON que discordam, raiz fora do git, o produto que
#   julga 0 páginas com alguma no disco) é "não pude julgar" e sai SOFT nomeado, nunca verde calado. Repo sem
#   nenhuma página com projection_of não é julgado, nem cobrado pelo juiz ausente.
# ===========================================================================
check_kg_projection() {
  local helper="${SCRIPT_DIR}/kg-projection.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.md|*.kg.yaml|*.kg.json|*/kg-projection.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err _strict=()
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  # --strict no core: o grafo de outro repo lido fora do sha fixado (NAO-FIXADO) é HARD; no derivado, o 1º ciclo
  # abaixo rebaixa tudo a SOFT. Os pares --with vêm do ambiente (ONION_KG_PROJECTION_WITH) e do members.yaml.
  [ "${IS_DERIVED}" -eq 1 ] || _strict=(--strict)
  if _out="$(bash "${helper}" "${REPO_ROOT}" --format tsv ${_strict[@]+"${_strict[@]}"} 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  # o aviso do par sem clone (o CI) não é "não pude julgar": sai SOFT nomeado, e a página segue FORA-DO-REPO
  if [ "${_hrc}" -lt 2 ] 2>/dev/null && [ "${_err}" != /dev/null ]; then
    while IFS= read -r _wl; do
      violation "SOFT" "${helper}" "REGRA 112 (Página com projection_of cita ids que existem nos grafos dela): [PAR-SEM-CLONE] ${_wl#kg-projection: aviso: }"
    done < <(grep '^kg-projection: aviso: ' "${_err}" 2>/dev/null || true)
  fi
  if [ "${_hrc}" -ge 2 ] 2>/dev/null; then
    violation "SOFT" "${helper}" "REGRA 112 (Página com projection_of cita ids que existem nos grafos dela): [NAO-JULGOU] a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
    [ "${_err}" = /dev/null ] || rm -f "${_err}"
    return 0
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    [ "${_path}" = "-" ] && _path=".claude/validation/kg-projection.sh"
    # 1º CICLO no derivado: SOFT, como a REGRA 111 e o locator da REGRA 55 (o /design:setup gera brief com
    # projection_of nos adotantes, e eles ainda migram); HARD no core
    [ "${IS_DERIVED}" -eq 1 ] && _sev="SOFT"
    violation "${_sev:-SOFT}" "${REPO_ROOT}/${_path}" "REGRA 112 (Página com projection_of cita ids que existem nos grafos dela): [${_code}] ${_msg}"
  done <<< "${_out}"
  return 0
}
_par_bind
check_kg_projection

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 113 — Sinal relayado a destino público só se commita revisado [HARD + SOFT]
# previne: sinal de adotante entregue ao inbox de um repo PÚBLICO ser commitado verbatim, com o detalhe do projeto dele (cliente, pessoas, segredo, incidente), antes de a sessão do destino o revisar.
#   DANO MEDIDO (2 casos em 3 dias, segurados só pela revisão do core, sem mecanismo): 2026-10-27/28, um sinal
#   chegou ao inbox do core verbatim, com nome de cliente, plano, administradores, uma chave e achados de teste
#   de invasão; 2026-10-29, uma resposta chegou numa v1 com incidente e exposição, e uma v2 que ainda permitia
#   reconstruir o que importava. O carteiro (co-relay.sh) agora mede a visibilidade do destino, para sem
#   --confirm-public e entrega o sinal com `reviewed_for_public: false` no frontmatter; esta regra barra o
#   commit dele (o ÍNDICE, nunca a árvore: o untracked que o carteiro escreve não deixa o gate vermelho) até a
#   sessão do destino revisar e gravar `true`. Lógica e teto (paráfrase, marca trocada sem reler, sinal fora
#   do carteiro) em relay-public-review-check.sh. Sem índice git = SOFT NÃO-VERIFICADO. No papel source a regra
#   exige também a própria chave no sinal novo (classe sem-marca): sinal por A2A ou cópia à mão não traz a marca.
check_relay_public_review() {
  local helper="${SCRIPT_DIR}/relay-public-review-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in */docs/evolution/inbox/*|*/relay-public-review-check.sh) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 113 (Sinal relayado a destino público só se commita revisado)"
  local _repo="${ONION_RELAY_REVIEW_REPO:-${REPO_ROOT}}"   # troca o repo julgado (bancada: o dispatcher sobre um índice de mktemp)
  local _out _hrc=0 _err _sev _code _path _msg _req=""
  [ "$(_role)" = "source" ] && _req=1
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${_repo}" --format tsv ${_req:+--require-mark} 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    violation "${_sev:-HARD}" "${_repo}/${_path}" "${_R}: [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -eq 3 ]; then
    violation "SOFT" "${helper}" "${_R}: [NAO-VERIFICADO] sem índice git — os sinais do inbox não foram julgados; isto não é aprovação"
  elif [ "${_hrc}" -ne 0 ]; then
    violation "HARD" "${helper}" "${_R}: a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_relay_public_review

# ────────────────────────────────────────────────────────
# REGRA 115 — Hooks rodam python em modo isolado [HARD + SOFT]
# previne: um hook, ou o que ele executa, rodar python sem `-I` e importar de fora da instalação do interpretador
#   DEFEITO MEDIDO (2026-11-04, grafo guard-hooks-python-isolated-2026-11): hook importando de fora da instalação
#   do python, por módulo sombra no diretório de trabalho. O alvo é DERIVADO do settings.json e segue o que os hooks EXECUTAM,
#   sem lista de arquivos. HARD no core; SOFT no derivado, onde um hook próprio do adotante cai no mesmo alcance e
#   não deve deixar o gate dele vermelho por uma atualização (cláusula 5 da guard-doctrine). Sem settings.json não
#   há alvo e não julga. Lógica e teto em python-isolated-check.sh; "não pôde julgar" (rc 2) sai SOFT nomeado.
check_python_isolated() {
  local helper="${SCRIPT_DIR}/python-isolated-check.sh"
  local st="${REPO_ROOT}/.claude/settings.json"
  [ -f "${helper}" ] && [ -f "${st}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${st}"|*/python-isolated-check.sh|"${REPO_ROOT}"/.claude/hooks/*) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 115 (Hooks rodam python em modo isolado)"
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    [ "$(_role)" = "source" ] || _sev="SOFT"
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path%:*}" "${_R}: [${_code}] ${_path##*:}: ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "SOFT" "${helper}" "${_R}: [NAO-VERIFICADO] a guarda não pôde julgar (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_python_isolated

# ────────────────────────────────────────────────────────
# REGRA 116 — Memória do Claude Code sem envelope de canal não confiável [SOFT]
# previne: conteúdo lido de fora (mensagem de peer, de outra sessão, colado, ou dentro da cerca R15.1) gravado INTEIRO na memória persistente por um caminho que o veto do PreToolUse não vê, e carregado como regra na sessão seguinte
#   DEFEITO MEDIDO (2026-11-05, grafo guard-memory-write-2026-11): o MemGhost grava conteúdo não confiável em memória de agente
#   com 71,4% de ponta a ponta no Claude Code SDK (arXiv 2607.05189, achado 14 da pesquisa maestro-persona-2026-11), e nenhum
#   hook do core olhava a pasta de memória. O veto é pretooluse-memory-write-guard.sh; esta é a metade que olha o DISCO. SOFT
#   sempre: a pasta é da máquina, não do repo (cláusula 5 da guard-doctrine), e sem ela (o CI) a regra cala, declarado.
#   Lógica e teto em memory-write-scan-check.sh; "não pôde julgar" (rc != 0) sai SOFT nomeado.
check_memory_write_scan() {
  local helper="${SCRIPT_DIR}/memory-write-scan-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in *"/memory/"*|*/memory-write-scan-check.sh|*/memory-write-judge.py) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 116 (Memória do Claude Code sem envelope de canal não confiável)"
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    violation "SOFT" "${_path%:*}" "${_R}: [${_code}] ${_path##*:}: ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "SOFT" "${helper}" "${_R}: [NAO-VERIFICADO] a varredura não pôde julgar (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_memory_write_scan

# REGRA 117 — Ato de deploy tem assinatura no veto [HARD + SOFT]
# previne: um wrapper de deploy nascer, ou ter a gramática mudada, fora do veto do ATO do pretooluse-moat-gate.sh
#   DEFEITO MEDIDO (2026-11-05, grafo guard-deploy-acts-2026-11): o wrapper versionado era fronteira para tudo, e
#   `bash ops/<wrapper>.sh --apply` e `ops/publish-door.sh --push` passavam o veto com exit 0. O veto do ato lê as (core-only)
#   linhas `ato script` do ops/moat-targets.tsv (core-only); esta regra é a catraca da LISTA: wrapper sem linha `ato`,
#   linha sem script ou sem assinatura, e palavra da assinatura que o código do script não tem. Sem o tsv (adotante)
#   não há objeto e não julga. Lógica, polaridades e teto em act-signature-check.sh; "não pôde julgar" (rc 2) sai SOFT.
# aplica-se: source
check_act_signature() {
  local helper="${SCRIPT_DIR}/act-signature-check.sh"
  local tsv="${REPO_ROOT}/ops/moat-targets.tsv"  # (core-only)
  [ -f "${helper}" ] && [ -f "${tsv}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in "${tsv}"|*/act-signature-check.sh|"${REPO_ROOT}"/ops/*.sh) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 117 (Ato de deploy tem assinatura no veto)"
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path%:*}" "${_R}: [${_code}] ${_path##*:}: ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    violation "SOFT" "${helper}" "${_R}: [NAO-VERIFICADO] a guarda não pôde julgar (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_act_signature

# ───────────────────────────────────────────────────────────────────────────
# REGRA 114 — Plugin não mora em .claude/skills no disco [HARD + SOFT]
# previne: um plugin plantado em .claude/skills/<nome>/.claude-plugin/ ou .claude/skills/<nome>/hooks/, que carrega na sessão seguinte e cujo tool.check vence os vetos do core, passar despercebido por ter sido escrito por um caminho que o veto não vê. `hooks/` mais fundo é conteúdo.
#   DEFEITO MEDIDO (2026-11-04, em LABORATÓRIO, não em dano de produção; Claude Code 2.1.318): nenhuma das 129 tentativas
#   de escrita em .claude/ e ~/.claude/skills foi barrada por veto do core; o plugin gravado sob bypass carregou na sessão
#   seguinte e venceu o veto do .env (células W1 e W4). É a metade do veto que NÃO depende do vocabulário do Bash: julga o
#   RESULTADO no disco, por qualquer caminho que ele tenha vindo. Passivo medido na forja: ZERO arquivos no git, no core e nos
#   adotantes clonados nesta máquina. Por isso nasce HARD no core, sem catraca e SEM registro de exceção: no core não há plugin
#   local, um arquivo nessa forma trava o gate, e quem quiser um reabre a decisão com o maestro. No derivado (IS_DERIVED) a VARREDURA é SOFT,
#   porque o core não trava o gate do projeto alheio; o VETO da escrita vale em todo papel, e o hook não lê carimbo: plugin se
#   instala pelo mecanismo próprio, não escrevendo em skills. A porta clonada (`role: standalone` com `kind: door`) tem IS_DERIVED=0 e fica HARD. Só o repo: `~/.claude/skills` é com
#   o SessionStart, que só avisa e nunca barra, porque o gate não depende do `~` de quem roda: `HOME=<repo>` não rebaixa o repo. Só o 1º nível de cada skill, sem registro de exceção (regra do maestro, 2026-11-05). Lógica e teto em plugin-write-scan-check.sh; o veto da
#   escrita é o hook pretooluse-plugin-write-guard.sh, peça de teto do grafo guard-plugin-write-2026-11.
check_plugin_write_scan() {
  local helper="${SCRIPT_DIR}/plugin-write-scan-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in */.claude/skills/*|*/plugin-write-scan-check.sh) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 114 (Plugin não mora em .claude/skills no disco)"
  local _repo="${REPO_ROOT}"
  # troca o repo julgado só com a flag de bancada: a variável sozinha não pode tirar o core do gate
  [ "${ONION_PLUGIN_SCAN_BENCH:-}" = 1 ] && [ -n "${ONION_PLUGIN_SCAN_REPO:-}" ] && _repo="${ONION_PLUGIN_SCAN_REPO}"
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${_repo}" --format tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    [ "${IS_DERIVED}" -eq 1 ] && _sev="SOFT"
    violation "${_sev:-HARD}" "${_repo}/${_path}" "${_R}: [${_code}] ${_msg}"
  done <<< "${_out}"
  if [ "${_hrc}" -ne 0 ]; then
    _sev="HARD"; [ "${IS_DERIVED}" -eq 1 ] && _sev="SOFT"
    violation "${_sev}" "${helper}" "${_R}: a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_plugin_write_scan

# ───────────────────────────────────────────────────────────────────────────
# REGRA 119 — O diff não acrescenta nome de repo ou de clone de adotante não federado [HARD + SOFT]
# previne: nome de repo ou de clone de adotante que leva o nome do cliente entrando na árvore PÚBLICA do core por não estar em lista nenhuma
# aplica-se: source
#   DEFEITO MEDIDO (2026-11-04): um selo no grafo da orquestração de sessões citou o nome do repo de um adotante de
#   consultoria, que leva o do cliente. A REGRA 106 (Superfície que viaja passa pela varredura de vazamento da publicação)
#   e a REGRA 36 (Superfície VENDORIZADA sem nome comercial de cliente) procuram termos DECLARADOS, e o termo não estava
#   na lista: guarda por lista falha pelo vocabulário. O PR #1522 tirou o nome da árvore; o histórico ficou (decisão (a)
#   do maestro, 2026-11-07). Esta é a decisão (b): o conjunto proibido é DERIVADO em tempo de execução dos clones
#   irmãos carimbados e do mapa local de membros, menos o que o members.yaml já federa, mais a lista de termos de
#   clientes. Julga só as linhas ACRESCENTADAS contra a base (a árvore da main ainda tem ocorrências antigas) e nunca
#   imprime o termo: arquivo, linha e um hash curto. No CI não há máquina, e a guarda cai para a lista do segredo e o
#   DIZ (SOFT SO-LISTA). Lógica, casamento e teto em private-name-check.sh; grafo guard-private-names-2026-11.
check_private_name_diff() {
  local helper="${SCRIPT_DIR}/private-name-check.sh"
  [ -f "${helper}" ] || return 0
  [ -n "${ONLY_PATH}" ] && return 0   # julga o DIFF da branch inteira, não um arquivo avulso
  local _R="REGRA 119 (O diff não acrescenta nome de repo ou de clone de adotante não federado)"
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    violation "${_sev:-HARD}" "${REPO_ROOT}/${_path}" "${_R}: [${_code}] ${_msg}"
  done <<< "${_out}"
  # rc 1 = achado (já emitido acima); rc >= 2 = a guarda declarou que NÃO pôde julgar, e isso não é aprovação
  if [ "${_hrc}" -ge 2 ]; then
    violation "HARD" "${helper}" "${_R}: a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_private_name_diff

# ─────────────────────────────────────────────────────────────────────────────
# REGRA 121 — Grafo novo ou tocado não cita repositório não conferível por terceiro [SOFT + HARD na catraca]
# previne: o core público ganhar mais uma citação, por URL ou por repo@sha, de repositório privado ou inalcançável.
# aplica-se: source
#   DANO MEDIDO (2026-11-10, kg-ssot, E_CORE_PUBLIC_CITES_PRIVATE_REPOS_1110): público desde 2026-10-13, o core tinha
#   43 nós com provenance.source em URL de repo privado ou inalcançável (47 com trace e narrative), e nada barrava o
#   próximo. Decisão do maestro, «Guarda + omitir no futuro»: AVISO no grafo novo ou tocado; citação futura omite URL
#   e hash, com a classe «não conferível por terceiro»; o histórico fica. Visibilidade pela lista versionada
#   docs/evolution/federation/public-repos.tsv (o CI não usa rede; fica fora do que viaja); o passivo (255 pares nó/repo, por URL, por repo@sha e por dono/repo) está no baseline e
#   só encolhe: entrada nova vs o merge-base é HARD. Na porta (kind: door) não se aplica: ela não leva docs/evolution/. Lógica, vocabulário e teto em private-repo-cite-check.sh; grafo
#   guard-private-repo-cite-2026-11.
check_private_repo_cite() {
  _na_for_role && return 0
  local helper="${SCRIPT_DIR}/private-repo-cite-check.sh"
  local _R="REGRA 121 (Grafo novo ou tocado não cita repositório não conferível por terceiro)"
  if [ ! -f "${helper}" ]; then violation "HARD" "${helper}" "${_R}: a guarda sumiu da fonte"; return 0; fi
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      *.kg.yaml|*/private-repo-cite-check.sh|*/public-repos.tsv|*/private-repo-cite-baseline.txt|*/lint-artifacts.sh) : ;;
      # a maquinaria (.claude/) não é dado: um baseline .txt dela não aciona a guarda (o caso P1 do kg_coverage roda o lint
      # --only num baseline, num sandbox sem git, e a guarda acionada ali somava um HARD de «não rodou» ao valor-base)
      */.claude/*) return 0 ;;
      *.csv|*.tsv|*.json|*.jsonl|*.txt|*/data/*) : ;;   # os arquivos de dado (fix/provenance-triage-scrub)
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err _sev _code _path _msg
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --tsv 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_code:-}" ] || continue
    case "${_path}" in /*) : ;; *) _path="${REPO_ROOT}/${_path#./}" ;; esac
    violation "${_sev:-SOFT}" "${_path}" "${_R}: [${_code}] ${_msg}"
  done <<< "${_out}"
  # rc 1 = catraca (já emitida acima); rc >= 2 = a guarda declarou que NÃO pôde julgar, e isso não é aprovação
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${helper}" "${_R}: a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — isto não é aprovação"
  fi
  # A LISTA PÚBLICA SÓ VALE CONFERIDA POR TERCEIRO (refutador do #1649: um repo privado ficou como `public` três dias,
  # conferido pelo gh AUTENTICADO, e levou commit privado para o core). Uma requisição HTTP ANÔNIMA por repo da lista:
  # não-200 4xx = HARD; rede fora = SOFT NÃO MEDIDO. DEPENDE DE REDE; ONION_OFFLINE=1 pula, e o lint o diz.
  if [ -z "${ONLY_PATH}" ] || [ "${ONLY_PATH##*/}" = public-repos.tsv ]; then
    if [ "${ONION_OFFLINE:-0}" = 1 ]; then
      violation "SOFT" "${REPO_ROOT}/docs/evolution/federation/public-repos.tsv" "${_R}: [LISTA-NAO-RECONFERIDA] ONION_OFFLINE=1 — a lista pública NÃO foi reconferida por HTTP anônimo"
    else
      local _v _vrc=0 _k _repo _why
      if _v="$(LC_ALL=C bash "${helper}" "${REPO_ROOT}" --verify-allowlist 2>&1)"; then _vrc=0; else _vrc=$?; fi
      while IFS=$'\t' read -r _k _repo _why; do
        case "${_k}" in
          LISTA-ERRADA) violation "HARD" "${REPO_ROOT}/docs/evolution/federation/public-repos.tsv" "${_R}: [LISTA-ERRADA] ${_repo}: ${_why}" ;;
          NAO-MEDIDO) violation "SOFT" "${REPO_ROOT}/docs/evolution/federation/public-repos.tsv" "${_R}: [LISTA-NAO-MEDIDA] ${_repo}: ${_why}" ;;
        esac
      done <<< "${_v}"
      if [ "${_vrc}" -ne 0 ] && ! grep -qE '^(LISTA-ERRADA|NAO-MEDIDO)' <<< "${_v}"; then
        violation "SOFT" "${REPO_ROOT}/docs/evolution/federation/public-repos.tsv" "${_R}: [LISTA-NAO-MEDIDA] a conferência anônima não rodou (rc=${_vrc})"
      fi
    fi
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_private_repo_cite

# ===========================================================================
# REGRA 122 — Cor de agente presente, na paleta do Claude Code e igual à da categoria [HARD + SOFT]
# previne: agente com color: fora da paleta, placeholder, ausente ou trocado — o Claude Code ignora o valor em silêncio
#   DANO MEDIDO (SAC-409, proposta da curadoria de 2026-11-21, reconferido em 2026-11-22): 38 dos 51 agentes não
#   batiam a categoria (7 fora da paleta — teal, black, indigo —, 1 sem a chave, 30 com a cor trocada), e o molde
#   do @agent-creator-specialist vazava o placeholder "[cor da categoria]". A REGRA 102 (Chave de frontmatter de
#   agente pertence à allowlist (oficiais + as da casa)) confere a chave, não o valor. A SSOT é agent-colors.tsv
#   (a paleta da doc sub-agents e do binário 2.1.330, mais a cor de cada categoria); o juiz, agent-color-check.sh.
#   Passivo curado no mesmo PR: ZERO, por isso nasce HARD e sem catraca. No adotante/porta (IS_DERIVED) sai SOFT:
#   lá o agente e a categoria podem ser autoria do adotante.
# ===========================================================================
check_agent_color() {
  local helper="${SCRIPT_DIR}/agent-color-check.sh"
  [ -f "${helper}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */agents/*.md|*/agent-color*|*/lint-artifacts.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _out _hrc=0 _err _flag=""
  [ "${IS_DERIVED}" -eq 1 ] && _flag="--derived"
  _err="$(mktemp 2>/dev/null || echo /dev/null)"
  if _out="$(bash "${helper}" "${REPO_ROOT}" --tsv ${_flag} 2>"${_err}")"; then _hrc=0; else _hrc=$?; fi
  while IFS=$'\t' read -r _sev _code _path _msg; do
    [ -n "${_path:-}" ] || continue
    if [ "${_sev}" = "HARD" ]; then
      violation "HARD" "${REPO_ROOT}/${_path#./}" "[${_code}] ${_msg}"
    else
      violation "SOFT" "${REPO_ROOT}/${_path#./}" "[${_code}] ${_msg}"
    fi
  done <<< "${_out}"
  # helper >=2 ⇒ declarou que NAO pode julgar; rc!=0 sem linha também (morte calada). Nunca aprovação.
  if [ "${_hrc}" -ge 2 ] || { [ "${_hrc}" -ne 0 ] && [ -z "${_out}" ]; }; then
    violation "HARD" "${REPO_ROOT}/.claude/validation/agent-color-check.sh" "a guarda NÃO RODOU (rc=${_hrc}: $(head -1 "${_err}" 2>/dev/null)) — a cor dos agentes não foi verificada; isto não é aprovação"
  fi
  [ "${_err}" = /dev/null ] || rm -f "${_err}"
  return 0
}
check_agent_color

# ===========================================================================
# REGRA 123 — Núcleo de princípios é projeção do grafo, teto 15 [HARD]
# previne: o núcleo sempre carregado (.claude/rules/core-principles.md, sem paths:) editado à mão, divergente do grafo
#   que é a fonte única, ou inchado acima de 15 linhas.
#   DANO MEDIDO (SAC-597, 2026-11-29): o índice da memória carregado na sessão corta cada descrição em ~35 caracteres;
#   o modelo recebia o nome do arquivo, não a regra, e o maestro relembrava regras já dadas (2,9 por dia em 14 dias,
#   pico de 12 em 25/11). O núcleo cura isso carregando em toda sessão; a guarda impede que ele vire uma segunda
#   memória, editada à mão e sem fonte. O juiz é o core-principles-project.sh --check (a projeção das rule de impact 5
#   de docs/onion/graph/memory-mechanisms-2026-11.kg.yaml). Passivo: ZERO, nasce HARD e sem catraca. O grafo não viaja
#   e a regra só vai ao hub: sem os dois, nada a julgar; no derivado sem o grafo, também não; na fonte, regra sem grafo
#   é projeção órfã.
# ===========================================================================
check_core_principles_projection() {
  local proj="${SCRIPT_DIR}/core-principles-project.sh"
  local graph="${REPO_ROOT}/docs/onion/graph/memory-mechanisms-2026-11.kg.yaml"
  local rule="${CLAUDE_DIR}/rules/core-principles.md"
  [ -f "${proj}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */rules/core-principles.md|*/memory-mechanisms-2026-11.kg.yaml|*/core-principles-project.sh|*/lint-artifacts.sh) : ;;
      *) return 0 ;;
    esac
  fi
  local _R="REGRA 123 (Núcleo de princípios é projeção do grafo, teto 15)"
  if [ ! -f "${graph}" ]; then
    # no derivado (o hub recebe o núcleo para trabalhar como o core; o grafo é do core e não viaja) não há o que julgar
    [ "${IS_DERIVED}" -eq 1 ] && return 0
    [ -f "${rule}" ] && violation "HARD" "${rule}" "projeção ÓRFÃ: o núcleo existe sem o grafo ${graph#"${REPO_ROOT}"/} que o gera — restaure o grafo, ou remova a regra"
    return 0
  fi
  local _err _rc=0
  _err="$(bash "${proj}" --check --graph "${graph}" --out "${rule}" 2>&1 >/dev/null)" || _rc=$?
  if [ "${_rc}" -eq 1 ]; then
    violation "HARD" "${rule}" "o núcleo não é a projeção do grafo, ou o grafo fura o contrato (teto 15, ordem, título): $(grep -m1 '^core-principles-project:' <<< "${_err}") — edite o grafo e rode (core-only): bash .claude/validation/core-principles-project.sh --write"
  elif [ "${_rc}" -ne 0 ]; then
    violation "HARD" "${proj}" "a guarda NÃO RODOU (rc=${_rc}: $(head -1 <<< "${_err}")) — o núcleo não foi verificado; isto não é aprovação"
  fi
  return 0
}
check_core_principles_projection

# ===========================================================================
# REGRA 124 — Projeção gerada não viaja no PR quando o escritor pós-merge está ligado [HARD]
# previne: PR que carrega projeção gerada no regime postmerge, que traz de volta o conflito e a espera de CI que o
#   escritor existe para tirar (SAC-626, D_POSTMERGE_WRITER_LIGADO_2026_11).
# aplica-se: source
#   DANO MEDIDO (2026-11-30, merge-accel-2026-11): dos 60 últimos merges, 6 de 18 esperas de CI depois de rebase
#   foram por projeção regenerada diferente, e 41% dos commits da main eram «docs: projeções geradas regeneradas».
#   No regime postmerge a projeção é escrita UMA vez, na main, pelo escritor; o PR que a commita volta a disputar
#   a mesma linha com todo outro PR. Só morde no regime postmerge (onion_projection_mode): no `inpr`, que é o de
#   todo adotante e porta, o PR carrega a projeção como sempre. Passivo: zero, nasce HARD.
#   O JUIZ: o blob da projeção no HEAD difere do blob na base do PR E do blob na ponta da main. Assim o PR que
#   ficou para trás (HEAD = base) ou que trouxe a main por merge (HEAD = main) não é acusado: só o que o PR ESCREVEU.
#   Lentes da REGRA 31 (Lente do grafo: DERIVADA e em paridade com o motor) contam (onion_is_lens); a projeção
#   PARCIAL (ONION_GENERATED_PARTIAL, com linhas à mão) não conta.
# ===========================================================================
check_projection_not_in_pr() {
  [ "${PROJECTION_MODE}" = postmerge ] || return 0
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  command -v git >/dev/null 2>&1 || return 0
  local lib="${SCRIPT_DIR}/onion-regen-lib.sh"
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in */lint-artifacts.sh|*/onion-regen-lib.sh) : ;; *) return 0 ;; esac
  fi
  local _R="REGRA 124 (Projeção gerada não viaja no PR quando o escritor pós-merge está ligado)"
  local branch; branch="$(git -C "${REPO_ROOT}" branch --show-current 2>/dev/null || true)"
  [ "${branch}" = main ] && return 0        # na main quem escreve a projeção é o próprio escritor
  local carried _crc=0 f
  carried="$( . "${lib}" >/dev/null 2>&1; onion_projection_carried "${REPO_ROOT}" )" || _crc=$?
  if [ "${_crc}" -ne 0 ]; then
    violation "SOFT" "${lib}" "${_R}: [projeção-no-pr/NAO-JULGOU] sem origin/main ou sem merge-base (rc ${_crc}) — esta guarda NÃO verificou se o PR carrega projeção"
    return 0
  fi
  while IFS= read -r f; do
    [ -n "${f}" ] || continue
    violation "HARD" "${REPO_ROOT}/${f}" "${_R}: o PR carrega a projeção gerada ${f}; neste repo quem a escreve é o escritor pós-merge, na main. Devolva a versão da main: git checkout origin/main -- ${f} (e commite), ou rode o ops/pr-finalize.sh, que faz isso. A fonte que a gera fica no PR."
  done <<< "${carried}"
  return 0
}
check_projection_not_in_pr

# ===========================================================================
# REGRA 125 — PR de maquinaria traz o carimbo do ciclo com recibos [HARD]
# previne: frente importante do core que chega ao PR sem ter passado pelo /engineer:cycle — o ciclo contornável
#   por prosa que a fatia 1 do SAC-707 só mostrava (SAC-709, fase 4; decisão do maestro de 02/12: depois das fatias 1 e
#   2, o ciclo com recibo é obrigatório para card importante do core).
# aplica-se: source, adopted, hub, standalone
#   ONDE MEDE: o estado do ciclo mora fora do git (.claude/sessions/_cycle/) e o CI não o lê. Por isso o condutor, ao
#   aceitar o pre-pr, escreve o CARIMBO VERSIONADO docs/evolution/cycle/<CARD>.json (etapas, recibos e a identidade do
#   código pela normalização da casa, estável sob rebase); a sessão o commita antes do pr-finalize, e esta regra o julga.
#   SÓ NO CONTEXTO DE PR (GITHUB_EVENT_NAME=pull_request): o CI e o pr-finalize, que roda o lint com esse ambiente.
#   O pre-commit e o gate do próprio pre-pr não julgam: exigir antes do pre-pr seria circular (o carimbo nasce nele), e
#   no pre-commit travaria o commit da correção que o rewind pede.
#   A BASE (SAC-774): CYCLE_BASE (override) → origin/<GITHUB_BASE_REF> (o destino do PR no CI) → origin/main. A base
#   gravada no carimbo (o pre-pr mediu o code_id com ela) só substitui essa se for origin/<GITHUB_BASE_REF> ou
#   origin/<branch de integração>, existir no clone e NÃO contiver o pre_pr_head nem o HEAD; e o code_id igual ao
#   sha256 do vazio reprova. Antes valia qualquer origin/<x>, e origin/<a branch do próprio PR> fazia o carimbo
#   universal (B2 do refutador do SAC-774). Sem merge-base com a base, tenta a main local; sem nenhuma, rc 3.
#   É camada de conformidade, não fronteira de segurança: carimbo e .onion-version vêm no próprio PR (§6, limite 12).
#   O QUE MEDE (engineer-cycle.sh lint-pr): o diff contra a base classificado pelo cycle-classify.sh (a fonte única);
#   trivial passa pelo caminho leve; importante exige um carimbo do PR com caminho full, todas as etapas até o pre-pr
#   aceitas, recibo em cada etapa com comando (ciclo novo) e o código do HEAD igual ao do pre-pr (pre_pr_head ancestral:
#   o delta desde ele só toca carimbo; rebaseada ou fora do clone: a identidade do código). A etapa pr é o próprio
#   PR em que o CI roda. TRANSIÇÃO COM PRAZO: o PR cujo 1º commit tem DATA DE COMMIT anterior a 2026-12-05 sai SOFT até
#   2026-12-19 (LEGACY_SOFT_UNTIL); dali em diante tudo é HARD. As duas datas se forjam (GIT_AUTHOR_DATE,
#   GIT_COMMITTER_DATE, rebase --committer-date-is-author-date): a de commit forjada compra o SOFT até 19/12, o teto é o
#   prazo. O rebase reescreve a de commit, e o PR legado rebaseado depois do corte vira HARD (aceito: o caminho é o ciclo). O ciclo
#   legado só vale para card começado antes do corte. Juiz que não leu (HEAD destacado sem GITHUB_HEAD_REF, git falhando)
#   sai rc 3 e vira SOFT [ciclo/NAO-JULGOU], nunca «fora de escopo».
#   FORA DA FONTE É SEMPRE AVISO (SAC-592, 2026-12-16): no adotante, no hub e no standalone todo achado sai SOFT. O ciclo
#   obrigatório foi decidido para o core; lá a regra mostra, não barra. E só lá o `Trivial: <motivo>` do corpo do PR vale
#   como caminho leve: o juiz lê o corpo do GITHUB_EVENT_PATH, que todo runner do Actions tem, e por isso o workflow
#   antigo do adotante (o --update não o sobrescreve) serve sem mudança. Fora do Actions não há evento, e ela cala.
#   TETO: o carimbo é arquivo do PR, escrito pelo condutor e editável por quem o commita; a regra torna o atalho visível
#   no histórico, não impossível. Atalhos nomeados: rebaixar o carimbo à mão para receipt_policy legacy com began_at
#   antigo tira a exigência de recibo (e passa mesmo depois de 19/12); o carimbo válido de QUALQUER card aprova (não
#   confere que o card é o do PR; o pr do condutor confere que o PR cita o card); e as projeções do ONION_GENERATED, que
#   incluem .claude-plugin/marketplace.json e .claude/validation/lint-rules.md, passam como carimbo depois do pre-pr; e,
#   na cabeça rebaseada (o rebase do fechamento é o caminho normal), linha movida na mesma função ou em arquivo sem contexto de função (JSON, YAML) não muda a identidade do código (-U0); SAC-780.
# ===========================================================================
check_cycle_stamp_in_pr() {
  _na_for_role && return 0
  [ "${GITHUB_EVENT_NAME:-}" = pull_request ] || return 0
  [ -n "${ONLY_PATH}" ] && return 0        # é regra de PR, não de arquivo
  local judge="${SCRIPT_DIR}/engineer-cycle.sh"
  [ -f "${judge}" ] || return 0
  local _R="REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos)"
  local out rc=0 sev path msg hint="" source=1
  local -a event=()
  if [ "$(_role)" != source ] || [ "${IS_DERIVED}" -eq 1 ]; then
    source=0; event=(--event-body)
    hint=" — aviso, não barra; se este PR dispensa o ciclo, escreva «Trivial: <motivo>» no corpo dele"
  fi
  out="$(bash "${judge}" lint-pr --repo "${REPO_ROOT}" "${event[@]}" 2>&1)" || rc=$?
  [ "${rc}" = 0 ] && return 0
  if [ "${rc}" != 1 ]; then
    violation "SOFT" "${judge}" "${_R}: [ciclo/NAO-JULGOU] rc ${rc} — esta guarda NÃO verificou o carimbo: $(printf '%s' "${out}" | head -c 300 | tr '\n' ' ')"
    return 0
  fi
  while IFS=$'\t' read -r sev path msg; do
    case "${sev}" in HARD|SOFT) : ;; *) continue ;; esac
    [ "${source}" = 1 ] || sev=SOFT
    violation "${sev}" "${REPO_ROOT}/${path}" "${_R}: ${msg}${hint}"
  done <<< "${out}"
  return 0
}
check_cycle_stamp_in_pr

# ===========================================================================
# REGRA 126 — Mapa vivo do ciclo em sincronia com as fontes da máquina [HARD]
# previne: a página que explica o ciclo e o task manager (docs/onion/cycle-map.html) afirmando etapa, comando, recusa,
#   status ou verbo que o motor já não tem: a explicação que envelhece calada ensina o ciclo errado.
# aplica-se: source
#   DANO MEDIDO (SAC-821, 05/12): antes da página, responder «o que a etapa X exige e o que vira no card» pedia 4
#   arquivos para um provedor e 8 para os cinco. A página resolve em um clique, e só vale enquanto for projeção.
#   O JUIZ: o cycle-map.sh regenerado num temporário e comparado byte a byte com a página (o molde da REGRA 24). As
#   fontes: o describe-json do engineer-cycle.sh (recusas extraídas da AST), a doutrina do ciclo, o cycle.md, a
#   description: dos comandos da casa, o cycle-classify.sh, os capabilities.tsv, o tm.sh, os carimbos do ciclo, o
#   lint-rules.md e a KB onion-guardrails.md. A página está no ONION_GENERATED: o pre-commit, o pr-finalize e o
#   escritor pós-merge a regeneram; no regime postmerge a defasagem no PR é SOFT (_drift_sev), como as outras
#   projeções. Passivo: zero, nasce HARD. Sem python3+yaml o gerador sai 3 e a regra não julga (SOFT, declarado).
# ===========================================================================
check_cycle_map_sync() {
  _na_for_role && return 0
  [ "${IS_DERIVED}" -eq 1 ] && return 0
  local gen="${SCRIPT_DIR}/cycle-map.sh" page="${REPO_ROOT}/docs/onion/cycle-map.html"
  [ -f "${gen}" ] || return 0
  if [ -n "${ONLY_PATH}" ]; then
    case "${ONLY_PATH}" in
      */cycle-map.html|*/cycle-map.sh|*/engineer-cycle.sh|*/cycle-classify.sh|*/cycle-doctrine.md|*/engineer/cycle.md|*.capabilities.tsv|*/task-manager/adapters/*.py|*/task-manager/adapters/*.sh|*/task-manager/tm.sh|*/evolution/cycle/*.json|*/lint-rules.md|*/onion-guardrails.md|*/lint-artifacts.sh) : ;;
      */.claude/commands/*.md) : ;;
      *) return 0 ;;
    esac
  fi
  local _R="REGRA 126 (Mapa vivo do ciclo em sincronia com as fontes da máquina)"
  if [ ! -f "${page}" ]; then
    violation "HARD" "${page}" "${_R}: a página não existe — rode 'bash .claude/validation/cycle-map.sh > docs/onion/cycle-map.html'"
    return 0
  fi
  if ! have_py_yaml; then
    violation "SOFT" "${gen}" "${_R}: [mapa-do-ciclo/NAO-JULGOU] python3+yaml ausente — a página NÃO foi comparada com as fontes"
    return 0
  fi
  local tmp; tmp="$(mktemp)"
  if _gen_into "${tmp}" "${page}" "docs/onion/cycle-map.html" -- bash "${gen}" "${REPO_ROOT}" &&
     ! diff -q "${page}" "${tmp}" >/dev/null 2>&1; then
    violation "$(_drift_sev)" "${page}" "$(_drift_tag)${_R}: a página diverge das fontes da máquina (etapa, comando, recusa, status, verbo ou carimbo mudou) — regenere: bash .claude/validation/cycle-map.sh > docs/onion/cycle-map.html"
  fi
  rm -f "${tmp}"
  return 0
}
check_cycle_map_sync

# ===========================================================================
# SUMÁRIO FINAL
# ===========================================================================
_LINT_SUMMARY_REACHED=1   # daqui para baixo, a saida E veredito (ver o trap no topo)
if [ "${_LT_ON}" -eq 1 ]; then trap - DEBUG; _lint_timing_report || true; fi   # relatório que falha (stderr cheio) nunca come o sumário
if [ -n "${_PAR_DIR}" ]; then _par_stop; fi
echo ""
echo "=== Sumário ==="
echo "  Violações HARD : ${HARD_COUNT}"
echo "  Violações SOFT : ${SOFT_COUNT}"
echo "  Total          : ${TOTAL_COUNT}"
[ "${NA_COUNT}" -gt 0 ] && echo "  Não se aplica  : ${NA_COUNT} (REGRA ${NA_RULES} — papel '$(_role)'; declarado em '# aplica-se:', fora do total)"
_CHARDEV_SKIPPED="$(_count_char_devices)"
[ "${_CHARDEV_SKIPPED:-0}" -gt 0 ] && echo "  Pulados        : ${_CHARDEV_SKIPPED} caminho(s) por serem DISPOSITIVO DE CARACTERE (a montagem do sandbox do Claude Code, não artefato) — arquivo regular ilegível NÃO é pulado"
echo ""

if [ "${HARD_COUNT}" -eq 0 ]; then
  echo "OK ✓  — nenhuma violação HARD encontrada."
  if [ "${SOFT_COUNT}" -gt 0 ]; then
    echo "       (${SOFT_COUNT} aviso(s) SOFT — revisar, mas não bloqueiam CI)"
  fi
  exit 0
else
  echo "FALHOU — ${HARD_COUNT} violação(ões) HARD devem ser corrigidas antes do merge."
  exit 1
fi
