#!/usr/bin/env bash
# =============================================================================
# durable-commit.sh — materializa a instalação Onion como OBJETO GIT (never-clobber).
#
# Usado pelo /meta:adopt: Fase 5 (adoção) e --update, APÓS aplicar + config + re-carimbar.
# Fecha o incidente-fonte 2026-07-08 (inbox/_processed/2026-07-08-proposta-branch-onion-vendor.md):
# o apply é `cp` na working tree; enquanto uncommitted, um DESCARTE de working-tree
# (git restore / git checkout -- . / reset --hard / remoção de worktree) apaga tudo — inclusive
# revertendo o .onion-version. (Verificado por dogfood: `git checkout` de branch SIMPLES carrega/
# bloqueia tracked sujo; quem destrói é o descarte.) Este helper commita a superfície Onion numa
# branch dedicada → a instalação vira objeto git durável, imune a qualquer descarte.
#
# Uso     : durable-commit.sh <DEST> <OP> <PIN> [BR]      (env SUBJECT=... sobrepõe o assunto)
#   DEST  = repo alvo · OP = adopt|update · PIN = source_commit curto
#   BR    = branch do commit (default: chore/onion-<OP>-<PIN>; a adoção passa onion/adopt,
#           branch que a Fase 2 já cria; o --update dedica chore/onion-update-<pin>)
#
# Never-clobber: staja SÓ a superfície Onion — código de produto uncommitted do maestro fica de fora.
# commit --no-verify por DEFAULT (worktree legacy sem node_modules: husky/lint-staged daria ENOENT e
# REVERTERIA); ONION_DURABLE_VERIFY=1 roda o gate do alvo (o --update/--promote-hub em branch dedicada).
# Gracioso: DEST não-git → aviso + exit 0. Nada a commitar → exit 0 (idempotente).
# Merge PENDENTE (o --update, SAC-1023): conclui o merge da onion/vendor com o MERGE_MSG e os hooks ligados. Exit 4,
#   sem tocar no merge: BR diferente da branch do merge (nunca troca de branch), MERGE_HEAD que não é o tip da
#   onion/vendor (merge alheio) ou arquivo ainda em conflito.
# ONION_REQUIRED_LIST=<arquivo> (opcional; ONION_REQUIRED_NUL=1 = separado por NUL): caminhos que TÊM de estar no commit — staja com
#   `-f` (atravessa .gitignore) e confere depois; faltou algum → exit 3 nomeando. Ver o bloco abaixo.
# Determinístico, sem jq. Exercitado por lint-selftest.sh (run_durable_commit_selftests).
# =============================================================================
set -uo pipefail

DEST="${1:?uso: durable-commit.sh <DEST> <OP> <PIN> [BR]}"
OP="${2:?OP (adopt|update) obrigatório}"
PIN="${3:?PIN (source_commit curto) obrigatório}"
BR="${4:-chore/onion-${OP}-${PIN}}"

git -C "${DEST}" rev-parse --git-dir >/dev/null 2>&1 \
  || { echo "⚠️  ${DEST} não é repo git — commit durável pulado." >&2; exit 0; }
# Repo SIM, raiz NÃO: um DEST dentro de outro repo faria o checkout e o commit abaixo no repo PAI
# (incidente de 2026-10-25, no cabeçalho do assert-dest.sh). Não-repo segue pulado acima, como sempre.
bash "$(dirname "${BASH_SOURCE[0]}")/assert-dest.sh" "${DEST}" || exit 2

# Branch do commit: entra se já existe, cria a partir do HEAD atual senão. A working tree segue INTACTA
# (só ganha ponteiro de branch + o commit) — NÃO é vendor-branch "que se usa direto".
# MERGE PENDENTE (o --update do vendor-branch.sh, SAC-1023): o commit durável CONCLUI o merge, nunca troca de
# branch. Medido: `checkout -b` com merge pendente apaga o MERGE_HEAD calado e o commit sai com um pai só.
_merging=0
if git -C "${DEST}" rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1; then
  _merging=1
  # Só o merge do FRAMEWORK se conclui aqui (MERGE_HEAD == tip da onion/vendor, por sha): um merge alheio na mesma
  # branch seria concluído com a mensagem e o gate errados (2ª passada do SAC-1023, achado 6).
  _mh="$(git -C "${DEST}" rev-parse -q --verify MERGE_HEAD 2>/dev/null || true)"
  _vt="$(git -C "${DEST}" rev-parse -q --verify refs/heads/onion/vendor 2>/dev/null || true)"
  if [ "${_mh}" != "${_vt}" ]; then
    echo "ERRO: há um merge pendente em ${DEST} que NÃO é o da onion/vendor (MERGE_HEAD ${_mh:0:12}) — o commit durável não conclui merge alheio. Conclua-o ou aborte com 'git merge --abort' e re-rode." >&2
    exit 4
  fi
  if [ -n "$(git -C "${DEST}" diff --name-only --diff-filter=U 2>/dev/null)" ]; then
    echo "ERRO: o merge da onion/vendor em ${DEST} ainda tem arquivos em CONFLITO — resolva os marcadores e 'git add', depois re-rode o commit durável:" >&2
    git -c core.quotePath=false -C "${DEST}" diff --name-only --diff-filter=U | sed 's/^/    /' >&2
    exit 4
  fi
  _cur="$(git -C "${DEST}" symbolic-ref --short -q HEAD || true)"
  if [ "${_cur}" != "${BR}" ]; then
    echo "ERRO: há um merge pendente em ${DEST} na branch '${_cur:-<HEAD destacado>}', e o commit durável foi pedido em '${BR}' — trocar de branch apagaria o merge. Conclua na branch do merge (BR=${_cur}) ou aborte com 'git merge --abort'." >&2
    exit 4
  fi
else
  git -C "${DEST}" rev-parse --verify "${BR}" >/dev/null 2>&1 \
    && git -C "${DEST}" checkout "${BR}" >/dev/null 2>&1 \
    || git -C "${DEST}" checkout -b "${BR}" >/dev/null 2>&1
fi

# Stage SÓ a superfície Onion (never-clobber do staging do maestro — produto fica de fora).
# Inclui os ARTEFATOS GERADOS na adoção (CLAUDE.md, inventário, .gitattributes, contextos de domínio) —
# achado de campo 2026-07-09 (adoção greenfield de um adotante de campo): sem eles, ficavam uncommitted = a mesma
# lacuna de durabilidade que #301 fecha p/ o framework. `git add` só staja o que mudou → seguro no --update.
# ⚠️ LICENSE-ONION / LICENSE-ONION-DOCS entram aqui porque o `emit-licenses.sh` as ESCREVE no alvo
# e sem staging elas ficariam untracked — chegariam e nunca seriam commitadas, sumindo num
# `git clean`. O NOME PRÓPRIO é deliberado: `LICENSE` na raiz rege o repositório inteiro por
# convenção, e entregá-lo assim declararia a titularidade do autor do core sobre o código do
# adotante (medido e recusado em 2026-09-15). Emissor e staging são um PAR: curar um só não entrega.
#
# ⚠️ E NÃO, esta lista NÃO é a 5ª cópia do manifesto de transporte — foi assim que eu a li primeiro,
# e a leitura estava errada. Ela usa `.claude` INTEIRO (superset das 8 raízes `.claude/*` da SSOT) e
# acrescenta os ARTEFATOS GERADOS na adoção, que não viajam do core: CLAUDE.md, docs/onion, os três
# contextos de domínio, .githooks. Propósitos diferentes — a SSOT diz o que COPIA, esta diz o que se
# COMMITA no alvo. Unificá-las quebraria a durabilidade dos gerados.
# ⚠️ `vendor/kg-ssot` entra pelo mesmo motivo do manifesto (SAC-149, 2026-10-15): o leitor do contrato do
# .kg.yaml passou a viajar, e sem ele nesta lista a ADOÇÃO nova o deixava UNTRACKED — o disco do maestro
# julgava o grafo e o clone do time saía rc 2. Medido pela família `adopter_shape` (ela roda num CLONE).
ONION_PATHS=(.claude docs/meta-specs docs/knowledge-base docs/sdaal docs/evolution vendor/kg-ssot \
             docs/onion docs/business-context docs/technical-context docs/compliance-context \
             CLAUDE.md CLAUDE.onion.md .gitattributes .prettierignore .githooks .env.example.onion \
             LICENSE-ONION LICENSE-ONION-DOCS)
add=(); for p in "${ONION_PATHS[@]}"; do [ -e "${DEST}/${p}" ] && add+=("${p}"); done
[ "${#add[@]}" -gt 0 ] && git -C "${DEST}" add -- "${add[@]}" 2>/dev/null
# O CONTRATO DO .kg.yaml ATRAVESSA `vendor/` IGNORADO (passada adversarial, 2026-10-15): repo PHP/Composer (e
# alguns Go) ignora `vendor/`, e o `git add` acima pula o caminho ignorado EM SILÊNCIO (o rc 1 morre no 2>/dev/null)
# — medido com este helper: rc 0, "instalação commitada", 0 arquivos de vendor/kg-ssot rastreados. O --update já
# força pela lista exigida; a adoção nova não forçava. Teto declarado: um vendor/kg-ssot PRÓPRIO do alvo e
# ignorado de propósito também seria forçado (nenhum adotante medido assim; os dois com vendor próprio o rastreiam).
if [ -d "${DEST}/vendor/kg-ssot" ] && git -C "${DEST}" check-ignore -q vendor/kg-ssot/LICENSE 2>/dev/null; then
  git -C "${DEST}" add -f -- vendor/kg-ssot 2>/dev/null \
    || echo "⚠️  vendor/kg-ssot está ignorado pelo .gitignore do alvo e o git add -f falhou — o clone do time fica sem o contrato do .kg.yaml." >&2
fi
# `.gitignore` NÃO RASTREADO (SAC-149, 2026-10-15, medido pela família `adopter_shape` num greenfield sem
# .gitignore): o `ensure-secret-gitignore.sh` o cria com os padrões de segredo, e sem este passo ele ficava
# UNTRACKED — o disco do maestro protegia o `.env`, o clone do time não. Entra quando NÃO está no HEAD nem no
# índice. Tetos declarados (passada adversarial): um .gitignore local que o usuário nunca commitou entra INTEIRO,
# com as linhas dele (aparece no diff do PR da adoção); e o .gitignore JÁ RASTREADO fica de fora, então as linhas
# de segredo que a adoção acrescentou a ele ficam só no disco até o dono commitá-las.
if [ -f "${DEST}/.gitignore" ] && ! git -C "${DEST}" cat-file -e HEAD:.gitignore 2>/dev/null \
   && [ -z "$(git -C "${DEST}" ls-files -- .gitignore 2>/dev/null)" ]; then
  git -C "${DEST}" add -- .gitignore 2>/dev/null
fi

# `.env.example` CRIADO PELO ONION (KG-vps-976, 2026-12-30): sem um próprio, o alvo recebe o do core, e ele ficava fora do
# commit. Só entra o que é, byte a byte, o da fonte: um arquivo do dono, não rastreado, pode ter segredo e não se toca.
# Rodado de dentro da casa, fonte e alvo são o MESMO arquivo (-ef) e a comparação não diz de quem ele é: fica fora.
# A fonte também tem de RASTREAR o arquivo: numa worktree irmã da casa, os dois lados são cópias do não rastreado do dono.
_ex="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." 2>/dev/null && pwd)/.env.example"
if [ -f "${DEST}/.env.example" ] && [ -z "$(git -C "${DEST}" ls-files -- .env.example 2>/dev/null)" ] \
   && ! [ "${_ex}" -ef "${DEST}/.env.example" ] && cmp -s "${_ex}" "${DEST}/.env.example" \
   && git -C "${_ex%/*}" ls-files --error-unmatch -- .env.example >/dev/null 2>&1; then
  git -C "${DEST}" add -- .env.example 2>/dev/null || echo "⚠️  .env.example do Onion está ignorado pelo .gitignore do alvo e ficou fora do commit." >&2
fi

# ── PROJEÇÕES QUE CONTAM O ÍNDICE só existem DEPOIS do add (adoção greenfield, 2026-10-13) ─────────
# `testing-inventory.md` (REGRA 80) e `testing-state.md` (REGRA 81) contam `git ls-files`. No greenfield
# o passo (8) do adopt roda com o índice VAZIO: os dois saem vazios, o helper os remove (certo: 0-byte
# é drift), e o alvo nasce com 2 HARD. A sessão da adoção curou rodando o helper de novo depois do
# `git add`. Aqui é esse mesmo movimento, no único lugar onde o índice já está populado e o commit
# ainda não saiu. Idempotente: no --update o índice já tinha tudo e a regeneração não muda nada.
# rc≠0 do helper NÃO aborta o commit durável (a instalação vale mais que a projeção; o gate do alvo
# cobra), mas é dito. Helper ausente ao lado deste (sandbox da bancada que copia só este script) = pula.
_regen="$(dirname "${BASH_SOURCE[0]}")/regen-ssot-projections.sh"
if [ -f "${_regen}" ] && [ -d "${DEST}/.claude/validation" ]; then
  if bash "${_regen}" "${DEST}" >/dev/null 2>&1; then
    for p in docs/onion .claude/validation/lint-rules.md; do
      [ -e "${DEST}/${p}" ] && git -C "${DEST}" add -- "${p}" 2>/dev/null
    done
  else
    echo "⚠️  regen-ssot-projections.sh saiu rc≠0 após o add — as projeções do índice podem faltar no commit (o gate do alvo cobra REGRAS 80/81)." >&2
  fi
fi

# ── ARQUIVO EXIGIDO atravessa o .gitignore (sinal de campo de um hub, 2026-10-04) ──────────────────
# `git add <dir>` PULA em silêncio todo arquivo NOVO que um .gitignore cubra — sem erro, rc=0. Num
# alvo cuja branch ignorava `.claude/`, o update reportou "merge limpo" e 17 arquivos novos do core
# nunca chegaram (entre eles um hook JÁ registrado no settings.json: erro em todo fim de turno).
# O `-f` NÃO pode ir no `.claude` inteiro — ali há o que é ignorado DE PROPÓSITO (sessions, worktrees,
# settings.local.json). Ele vai só na lista EXATA que o chamador sabe ter transportado, e a
# pós-condição confere que cada um está no índice: o que faltar é NOMEADO e o exit é 3.
if [ -n "${ONION_REQUIRED_LIST:-}" ]; then
  [ -r "${ONION_REQUIRED_LIST}" ] || { echo "ERRO: ONION_REQUIRED_LIST ilegível: ${ONION_REQUIRED_LIST}" >&2; exit 3; }
  # ONION_REQUIRED_NUL=1 → lista separada por NUL (o vendor-branch a produz assim: nome acentuado ou com
  # espaço nunca é escapado). Sem ele, um caminho por linha. Internamente tudo vira NUL.
  _rq="$(mktemp)"; trap 'rm -f "${_rq}"' EXIT
  if [ "${ONION_REQUIRED_NUL:-0}" = 1 ]; then LC_ALL=C sort -zu "${ONION_REQUIRED_LIST}" > "${_rq}"
  else grep -v '^$' "${ONION_REQUIRED_LIST}" | tr '\n' '\0' | LC_ALL=C sort -zu > "${_rq}"; fi
  if [ -s "${_rq}" ]; then
    # AUSENTE da árvore é nomeado ANTES do add: um pathspec que não casa aborta o `git add` INTEIRO, e
    # 1 faltante virava N "faltantes" no relatório (Elenxo, executado com 3 presentes + 1 ausente).
    _absent="$(while IFS= read -r -d '' _f; do [ -e "${DEST}/${_f}" ] || printf '%s\n' "${_f}"; done < "${_rq}")"
    if [ -n "${_absent}" ]; then
      echo "ERRO: $(grep -c . <<< "${_absent}") arquivo(s) EXIGIDO(S) ausentes da árvore — nada foi forçado:" >&2
      head -20 <<< "${_absent}" | sed 's/^/    /' >&2
      exit 3
    fi
    # `--literal-pathspecs`: `x[1].md` é o arquivo `x[1].md`, nunca o glob que forçaria `x1.md` ignorado.
    git --literal-pathspecs -C "${DEST}" add -f --pathspec-from-file="${_rq}" --pathspec-file-nul 2>&1 >/dev/null \
      | sed 's/^/  git add -f: /' >&2
    _miss="$(git -C "${DEST}" ls-files --cached -z 2>/dev/null | LC_ALL=C sort -zu \
             | LC_ALL=C comm -z -13 - "${_rq}" | tr '\0' '\n')"
    if [ -n "${_miss}" ]; then
      echo "ERRO: $(grep -c . <<< "${_miss}") arquivo(s) EXIGIDO(S) presentes na árvore mas RECUSADOS pelo git add:" >&2
      head -20 <<< "${_miss}" | sed 's/^/    /' >&2
      exit 3
    fi
  fi
fi

# Guard nada-a-commitar (re-run idempotente).
if [ "${_merging}" = 0 ] && git -C "${DEST}" diff --cached --quiet 2>/dev/null; then
  echo "Onion: nada novo a commitar (instalação já durável em ${BR})."
  exit 0
fi

# ASSUNTO EM pt-BR (sinal de campo de um adotante, 2026-09-04): o prefixo Conventional é contrato de
# máquina (inglês), o ASSUNTO é narrativa (pt-BR) — code-standards.md §3.4, ratificado em 2026-08-03. O
# helper emitia "adopt to pin <x>" e a revisão adversarial do adotante pegou o desvio. `SUBJECT=` permite
# ao alvo com outra política passar o seu; sem ele, o default segue a política da casa.
case "${OP}" in
  adopt)  _subj="adotar o Onion no pin ${PIN}" ;;
  update) _subj="atualizar o Onion para o pin ${PIN}" ;;
  *)      _subj="${OP} no pin ${PIN}" ;;
esac
[ -n "${SUBJECT:-}" ] && _subj="${SUBJECT}"
# ASSINATURA (2026-10-06, medido nas adoções de dois adotantes): o commit de adoção saía
# SEM a assinatura, e as duas sessões fizeram amend à mão. Vale a do PRÓPRIO adotante (`attribution.commit` do
# settings.json DELE, que o merge never-clobber preserva — PR #936); sem ela, o commit sai sem assinatura.
_sig=""
if [ -f "${DEST}/.claude/settings.json" ] && command -v python3 >/dev/null 2>&1; then
  _sig="$(python3 -c 'import json,sys
try: print((json.load(open(sys.argv[1])).get("attribution") or {}).get("commit") or "")
except Exception: print("")' "${DEST}/.claude/settings.json")"
fi
# A LINHA DA SESSÃO (2026-11-07): a assinatura do alvo não diz de qual sessão o commit veio. Ela entra
# logo abaixo da assinatura, como em todo commit da casa, e SÓ quando a sessão é conhecida no ambiente
# (session-trailer.sh: nunca inventa; sem sessão, a nota sai no stderr). A herdada na assinatura sai antes.
# >>> D_CURE-session-trailer-durable (run_vendor_push_trailer_selftests remove ESTE bloco) >>>
_st="$(dirname "${BASH_SOURCE[0]}")/session-trailer.sh"
if [ -f "${_st}" ]; then
  _sig="$(grep -v '^Claude-Session:' <<< "${_sig}" || true)"   # a herdada (de outra sessão) sai
  _trailer="$(bash "${_st}" --note)"
  [ -n "${_trailer}" ] && _sig="${_sig:+${_sig}$'\n'}${_trailer}"
fi
# <<< D_CURE-session-trailer-durable <<<
_msg=(-m "chore(onion): ${_subj}")
[ -n "${_sig}" ] && _msg+=(-m "${_sig}")
# ── --no-verify é o DEFAULT, e ONION_DURABLE_VERIFY=1 o desliga (F1 das portas, SAC-89, 2026-10-09) ──
# O default existe pela adoção: o 1º commit de uma worktree legacy sem node_modules morre no husky
# (ENOENT) e o lint-staged REVERTE. Mas o --update e o --promote-hub commitam num alvo que JÁ tem o
# gate do Onion instalado, numa branch dedicada que vai a PR — ali pular o gate é pular a única
# checagem local do adotante. Com VERIFY=1 o hook roda; se ele recusa, o erro dele é mostrado e o
# exit é 1: a mudança fica aplicada e NÃO commitada na branch dedicada, à vista, para o maestro curar.
# Concluir o merge do framework: a mensagem é a que o vendor-branch.sh gravou no MERGE_MSG (assunto, assinatura do
# adotante e a linha da sessão), não a de instalação.
_gcc=()
if [ "${_merging}" = 1 ]; then
  _mm="$(git -C "${DEST}" rev-parse --path-format=absolute --git-path MERGE_MSG 2>/dev/null || true)"
  # --cleanup=strip: depois de um conflito o MERGE_MSG traz o bloco «Conflicts:» comentado, e é o git quem o tira com
  # o core.commentChar do adotante (um awk nosso só conhecia o «#»: 4ª passada do SAC-1023). O strip explícito anula o
  # commit.cleanup=scissors; a tesoura sai por ser comentário. Com core.commentChar=auto o merge grava «#», mas o
  # commit escolheria outro caractere (a mensagem já tem «#») e não tiraria nada: fixa-se o «#» (5ª passada).
  # LIMITE declarado: linha da assinatura do adotante que COMECE com o commentChar também sai.
  [ -n "${_mm}" ] && [ -s "${_mm}" ] && _msg=(--cleanup=strip -F "${_mm}")
  # o git aceita o valor sem caixa (AUTO, Auto)
  case "$(git -C "${DEST}" config --get core.commentChar 2>/dev/null || true)" in [Aa][Uu][Tt][Oo]) _gcc=(-c core.commentChar='#') ;; esac
fi
_nv=(--no-verify)
[ "${ONION_DURABLE_VERIFY:-0}" = 1 ] && _nv=()
[ "${_merging}" = 1 ] && _nv=()   # concluir o merge do framework: o gate do alvo roda SEMPRE (SAC-1023)
# pre-commit ATIVO que não é o do Onion (husky encadeado, sidecar): ele roda sobre o delta inteiro do framework, e um
# formatador nele (lint-staged + prettier --write) o reescreveria; só o template do Onion pula o lint-staged no merge.
# Os hooks seguem ligados (pulá-los reabriria o merge sem gate do adotante cujo husky encadeia o Onion): o risco é DITO.
if [ "${_merging}" = 1 ]; then
  _hk="$(git -C "${DEST}" rev-parse --path-format=absolute --git-path hooks 2>/dev/null || true)"
  if [ -n "${_hk}" ] && [ -f "${_hk}/pre-commit" ] && ! grep -qF 'Onion — pre-commit hook NATIVO' "${_hk}/pre-commit" 2>/dev/null; then
    echo "⚠️  Onion: o pre-commit ativo (${_hk}/pre-commit) não é o do Onion e roda sobre o framework que chega; se ele formata (lint-staged), ponha .claude/ no .prettierignore e no ignore do eslint antes de concluir." >&2
  fi
fi
# ${a[@]+"${a[@]}"}: array VAZIO sob `set -u` é «unbound variable» no bash 3.2 (macOS) e 4.3; o _gcc é vazio fora do
# commentChar=auto e o _nv sob VERIFY=1 e no merge pendente (6ª passada do SAC-1023, medido nos dois bashes).
_cout="$(git ${_gcc[@]+"${_gcc[@]}"} -C "${DEST}" commit ${_nv[@]+"${_nv[@]}"} "${_msg[@]}" 2>&1)" \
  && { echo "Onion: instalação commitada em ${BR} (durável — imune a descarte de working-tree)$([ "${#_nv[@]}" = 0 ] && echo '; gate do alvo RODOU')."; exit 0; } \
  || { echo "⚠️  commit durável falhou em ${DEST} (${BR})$([ "${#_nv[@]}" = 0 ] && echo ' — o GATE do alvo recusou; a mudança segue aplicada e não commitada nesta branch')." >&2
       printf '%s\n' "${_cout}" | tail -15 | sed 's/^/    /' >&2; exit 1; }
