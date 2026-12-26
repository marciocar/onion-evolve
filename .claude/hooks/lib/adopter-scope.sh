#!/usr/bin/env bash
# lib do MODO DE ADOTANTE dos vetos (2026-11-05, REGRA 118) — sourced por pretooluse-merge-gate.sh e
# pretooluse-adopter-guard.sh; nunca executado só.
#
# ── POR QUE EXISTE (medido, não suposto) ──────────────────────────────────────────────────────────────
# Em 2026-11-05 a curadoria rodou 31 formas de ato com os 5 hooks e o cwd no repo dela, e 27 passaram. O
# merge-gate virava AVISO sem `ops/pr-merge-verified.sh` (core-only) no projeto, e o moat-gate saía cedo sem
# `ops/moat-targets.tsv` (core-only): `git push origin main`, `gh pr merge N` e `git -C <core> commit` passavam
# todos com exit 0. E a proteção de branch no host dá 403 nos repos dos adotantes (plano gratuito). Os
# adotantes desta máquina mergeiam pelo script do core chamado por CAMINHO ABSOLUTO (`bash
# /home/<u>/onion-evolve/ops/pr-merge-verified.sh N --repo <dono>/<repo>`, medido nos transcritos de
# curadoria e kg-ssot), e o kg-ssot digitou `gh pr merge` direto duas vezes em 2026-10-08.
#
# ── O QUE RESOLVE ─────────────────────────────────────────────────────────────────────────────────────
#  · o PAPEL do projeto pelo carimbo `.claude/.onion-version` (`role: adopted|hub|standalone`); sem carimbo,
#    ou com outro papel, não é adotante e nada aqui se arma;
#  · o CHECKOUT LOCAL DO CORE: a linha `core` do arquivo local, ou o `adopted_from:` do carimbo quando ele é um
#    diretório (a adoção por caminho local grava o caminho; a por URL grava a URL, e aí só o arquivo resolve);
#  · os REPOS REGISTRADOS: o core, os `local_path` do `docs/evolution/federation/members.yaml` (core-only) dele, e as
#    linhas `repo` do arquivo local. As linhas `allow` isentam um caminho (o hub que adota para baixo).
#
# ── O ARQUIVO LOCAL DO ADOTANTE: .claude/adopter-guard.tsv ────────────────────────────────────────────
#   # comentário
#   core	/home/<u>/onion-evolve        ← o checkout local do core (lê o members.yaml e acha o merge verificado)
#   repo	/home/<u>/outro-repo          ← repo alheio a mais, além dos do members.yaml
#   allow	/home/<u>/filho-do-hub        ← caminho que a sessão PODE escrever, mesmo registrado
# Uma diretiva por linha, separada por TAB ou espaço; caminho ABSOLUTO (ou `~/…`), sem espaço no nome. Linha
# fora disto é ignorada aqui e acusada pela REGRA 118 (adopter-veto-check.sh). O arquivo é do adotante; o
# /meta:adopt (adoção e --update, na sessão do core) só escreve a linha `core` pelo
# .claude/utils/adopt/adopter-guard-core.sh (decisão de 2026-11-06), nunca as outras, e não o apaga.
#
# TETO: só lê o members.yaml do core NESTA máquina, pelo caminho; clone que nenhuma das três fontes nomeia não
# é registrado (o veto de repo alheio cala para ele). Caminho com espaço não se declara. A POSSE REGISTRADA (SAC-892,
# onion_adopter_owner_grants, abaixo) lê o members.yaml de refs/remotes/origin/main (o último fetch), não a cópia de trabalho.

ONION_ADOPTER_TSV_REL=".claude/adopter-guard.tsv"

# onion_adopter_role <raiz> — imprime o papel de adoção e sai 0; sai 1 fora de adopted|hub|standalone
onion_adopter_role() {
  local f="${1:-.}/.claude/.onion-version" r
  [ -f "$f" ] || return 1
  r="$(sed -nE 's/^role:[[:space:]]*([A-Za-z_-]+).*$/\1/p' "$f" 2>/dev/null | head -n 1)"
  # a PORTA pública (kind: door, ex.: a standalone) carimba role: standalone, mas quem a clona não tem caminho verificado
  # de merge nem lista: não é adotante desta máquina (refutador, achado 1 — o veto travava o usuário público)
  grep -qE '^kind:[[:space:]]*door([[:space:]]|$)' "$f" 2>/dev/null && return 1
  case "$r" in adopted|hub|standalone) printf '%s\n' "$r" ;; *) return 1 ;; esac
}

# _onion_adopter_tsv <raiz> <diretiva> — os caminhos da diretiva no arquivo local, com `~/` expandido
_onion_adopter_tsv() {
  local t="${1:-.}/${ONION_ADOPTER_TSV_REL}"
  [ -f "$t" ] || return 0
  awk -v k="$2" '!/^[[:space:]]*#/ && $1 == k && NF >= 2 { print $2 }' "$t" 2>/dev/null \
    | while IFS= read -r p; do
        case "$p" in "~/"*) p="${HOME}/${p#"~/"}" ;; esac
        case "$p" in /*) printf '%s\n' "${p%/}" ;; esac
      done
}

# onion_adopter_core <raiz> — o checkout local do core (diretório existente); sai 1 quando não se resolve
# a memória do core no processo do hook (SAC-892): resolver o core custa ~57 ms com a máquina carregada (medido em 07/12),
# e o hook o resolvia em cada função. O hook chama onion_adopter_core_memo uma vez; as subshells herdam a variável (não
# exportada). Zerada aqui, ao carregar a lib, para que nenhum valor do ambiente valha.
_ONION_CORE_MEMO_ROOT=""; _ONION_CORE_MEMO=""
onion_adopter_core_memo() {  # <raiz> — resolve uma vez e guarda (vazio quando não se resolve)
  _ONION_CORE_MEMO="$(_ONION_CORE_MEMO_ROOT="" onion_adopter_core "${1:-.}")" || _ONION_CORE_MEMO=""
  _ONION_CORE_MEMO_ROOT="${1:-.}"
}
onion_adopter_core() {
  local root="${1:-.}" c
  if [ -n "$_ONION_CORE_MEMO_ROOT" ] && [ "$_ONION_CORE_MEMO_ROOT" = "$root" ]; then
    [ -n "$_ONION_CORE_MEMO" ] || return 1; printf '%s\n' "$_ONION_CORE_MEMO"; return 0
  fi
  c="$(_onion_adopter_tsv "$root" core | head -n 1)"
  if [ -z "$c" ]; then
    c="$(sed -nE 's/^adopted_from:[[:space:]]*"?([^"[:space:]]+)"?.*$/\1/p' "${root}/.claude/.onion-version" 2>/dev/null | head -n 1)"
    case "$c" in "~/"*) c="${HOME}/${c#"~/"}" ;; /*) : ;; *) c="" ;; esac
  fi
  [ -n "$c" ] && [ -d "$c" ] || return 1
  printf '%s\n' "${c%/}"
}

# onion_adopter_repos <raiz> — um caminho registrado por linha (o core, os local_path do members.yaml dele, as
# linhas `repo`). Inclui o próprio projeto quando o registro o lista: quem julga exclui o próprio pelo
# git-common-dir, que também cobre as worktrees dele.
onion_adopter_repos() {
  local root="${1:-.}" core m
  core="$(onion_adopter_core "$root")" || core=""
  {
    [ -n "$core" ] && printf '%s\n' "$core"
    m="${core}/docs/evolution/federation/members.yaml"
    [ -n "$core" ] && [ -f "$m" ] && awk '
        /^[[:space:]]+local_path:/ { v = $0; sub(/^[[:space:]]+local_path:[[:space:]]*"?/, "", v); sub(/["#[:space:]].*$/, "", v); if (v ~ /^\//) print v }' "$m"
    _onion_adopter_tsv "$root" repo
  } | sed 's#/*$##' | awk 'NF && !seen[$0]++'
}

# ── A CONCESSÃO DO DONO (D_I3_ONE_OWNER_ORCHESTRATED_WRITERS_1129, 2026-11-29, card SAC-575) ─────────────────────────
# O I3 passou de «um escritor por repo» a «um dono por repo, com escritores orquestrados». O dono de um repo registrado
# concede a ESTA sessão escrever numa worktree própria do repo dele, com prazo, por uma linha em .claude/owner-grants.tsv
# NO CHECKOUT PRINCIPAL DELE (o arquivo que o veto proíbe a esta sessão escrever, então a concessão não se forja daqui):
#   grant	<raiz do escritor>	<worktree concedida>	<branch>	<vence AAAA-MM-DD>	[<ref: card ou PR>]
# Ela vale, e a worktree entra como um `allow`, só quando TODAS valem:
#   · a raiz do escritor é esta raiz (realpath), e o repo do arquivo é um registrado que não é este projeto;
#   · a worktree concedida existe, é uma worktree DESTE repo do dono (o mesmo git-common-dir) e NÃO é o checkout principal
#     dele (condição 3: o escritor nunca escreve no checkout do dono);
#   · a worktree tem o gitdir PRÓPRIO (<common>/worktrees/<nome>: trocar o arquivo .git dela para o do dono invalida) e
#     está NA branch concedida (trocar de branch invalida: a concessão é de uma branch, não da worktree);
#   · o prazo é uma data real AAAA-MM-DD, hoje (UTC) não passou dele e ele não vai além de 30 dias.
# Saída: «<worktree><TAB><branch>», uma por linha (o juiz amarra o push à branch; o allow de caminho usa só a 1ª coluna).
# O que não casa é ignorado (o veto segue como antes). TETO: conformidade, não fronteira; o dono escreve o arquivo à mão
# ou pelo commit dele (o rastro da condição 5), e a guarda não confere quem o escreveu.
ONION_OWNER_GRANTS_REL=".claude/owner-grants.tsv"
ONION_OWNER_GRANT_MAX_DAYS=30   # prazo máximo de uma concessão, contado de hoje (2ª passada do refutador: sem teto, 9999-12-31 era allow eterno)
_onion_common() { git -c core.fsmonitor=false -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null | xargs -r realpath -m -- 2>/dev/null; }
# onion_adopter_grants <raiz> [repos] — as worktrees concedidas a esta raiz, uma por linha («<worktree><TAB><branch>»):
# as da linha do owner-grants.tsv (no prazo) e as da POSSE REGISTRADA (onion_adopter_owner_grants, abaixo). A mesma
# worktree nas duas fica uma vez só, a da linha (que vem antes).
onion_adopter_grants() {
  local fg og
  fg="$(_onion_adopter_file_grants "$@")"; og="$(onion_adopter_owner_grants "${1:-.}")"
  if [ -z "$og" ]; then [ -z "$fg" ] || printf '%s\n' "$fg"; return 0; fi
  printf '%s\n%s\n' "$fg" "$og" | awk -F'\t' 'NF && !seen[$1]++'
}

# ── A POSSE REGISTRADA (SAC-892, 2026-12-07) ───────────────────────────────────────────────────────────────────────────
# Defeito medido: em 07/12 a sessão que opera os serviços da VPS ficou parada na worktree de um deles (SAC-879) até o maestro rodar o grant
# pelo `!`, embora o members.yaml já a registrasse como owner_session dos repos de serviço (D_SERVICE_REPOS_OWNER_VPS_OPS_1120).
# A concessão por linha tem teto de 30 dias e é ato do maestro; a posse registrada é permanente e passou por PR.
# Aqui a concessão se DERIVA do registro, na mesma forma da linha, e cai no MESMO juiz (lista fechada de git, push amarrado
# à branch, forma estrita `git -C <wt> -c core.hooksPath=/dev/null -c core.fsmonitor=false <sub>`). Vale quando TODAS valem:
#   · o registro é o members.yaml de refs/remotes/origin/main do core local (ref completa: `origin/main` resolveria antes
#     tag ou branch local de mesmo nome; a catraca: só conta depois de PR e merge; a cópia de
#     trabalho do core não conta, e este código nunca o escreve);
#   · a CASA do escritor: o checkout principal do repo da raiz (o git-common-dir dela, então a worktree da casa também é a
#     casa) é o local_path de exatamente um membro, que declara owner_session S e vendoriza o Onion (não é kind method,
#     door nem source, nem onion_version n/a: a sessão aberta num clone de serviço não ganha os irmãos, como na catraca
#     do merge verificado);
#   · o ALVO é outro membro com a MESMA owner_session S, que não é source nem door;
#   · a worktree é do repo alvo, NÃO é o checkout principal dele (o .git dela é arquivo, não diretório), tem o gitdir
#     próprio (<lp>/.git/worktrees/<nome>) com o elo nos dois sentidos e está numa branch nomeada que não é main, master nem a integration_branch do alvo.
# O NOME DA SESSÃO: o harness não o entrega ao hook (medido no 2.1.337: no ambiente do hook há CLAUDE_PROJECT_DIR,
# CLAUDE_CODE_SESSION_ID e TMUX, que é o socket, não o nome). A sessão é a RAIZ do projeto casada com o local_path, a mesma
# regra da catraca do merge verificado («o repo da sessão → a owner_session dele»). CONFORMIDADE, não fronteira: qualquer
# processo aberto naquela pasta é «a dona».
# FORA DE PROPÓSITO: o fast-forward do checkout principal do alvo. Medido em 07/12: os containers dos 6 serviços rodam com
# o working_dir do compose no checkout principal, então avançá-lo muda a config do serviço vivo; é ato perto de deploy e
# segue do maestro (princípio 6). TETO: lê o origin/main do core desta máquina como o último fetch o deixou; membro com
# local_path ausente ou sem worktree não concede nada; o caminho quente de todo adotante paga um `git show` e um awk.
ONION_MEMBERS_REL="docs/evolution/federation/members.yaml"
# _onion_owner_targets <q> (stdin: o members.yaml) — um awk só: com a casa (o membro cujo local_path é <q>) dona de S e
# vendorizada, imprime «HOME<TAB>lp» e os alvos «lp<TAB>integration_branch» de mesma owner_session S que não são source
# nem door; «SELF» quando <q> é o local_path de um membro sem alvos; senão nada
_onion_owner_targets() {
  awk -v q="$1" '
    function val(l) { sub(/^[[:space:]]+[a-z_]+:[[:space:]]*/, "", l); sub(/[[:space:]]+#.*$/, "", l); sub(/[[:space:]]*\(.*$/, "", l); gsub(/["'"'"']/, "", l); sub(/[[:space:]]+$/, "", l); return l == "" ? "-" : l }
    function flush() { if (id != "") { n++; K[n] = k; O[n] = o; P[n] = lp; V[n] = v; B[n] = ib }; id = ""; k = o = lp = v = ib = "-" }
    BEGIN { k = o = lp = v = ib = "-" }
    /^  -[[:space:]]+id:/ { flush(); id = "x"; next }
    id != "" && /^    kind:/ && k == "-" { k = val($0) }
    id != "" && /^    owner_session:/ && o == "-" { o = val($0) }
    id != "" && /^    local_path:/ && lp == "-" { lp = val($0); sub(/\/+$/, "", lp) }
    id != "" && /^    onion_version:/ && v == "-" { v = val($0) }
    id != "" && /^    integration_branch:/ && ib == "-" { ib = val($0) }
    END { flush(); h = 0
          for (i = 1; i <= n; i++) if (P[i] == q) { if (h) exit; h = i }
          if (!h) exit
          if (O[h] == "-" || V[h] == "n/a" || K[h] == "method" || K[h] == "door" || K[h] == "source") { print "SELF"; exit }
          for (i = 1; i <= n; i++) if (i != h && O[i] == O[h] && K[i] != "source" && K[i] != "door" && P[i] != P[h]) t = t P[i] "\t" B[i] "\n"
          if (t != "") printf "HOME\t%s\n%s", P[h], t; else print "SELF" }'
}
# onion_adopter_owner_targets <raiz> — os repos que o registro dá a esta sessão, pelas condições acima: «HOME<TAB>casa» e,
# por linha, «<checkout principal><TAB><integration_branch>»; nada quando a posse não se prova (registro ilegível incluso)
onion_adopter_owner_targets() {
  local root="${1:-.}" core rr reg out home
  core="$(onion_adopter_core "$root")" || return 0
  rr="$(cd -P -- "$root" 2>/dev/null && pwd)" || return 0
  # o registro é lido UMA vez por chamada (revisão do pre-pr: a raiz que é worktree da casa lia duas), pela ref
  # COMPLETA: `origin/main` resolve antes uma tag ou branch local de mesmo nome, e um members.yaml forjado nela daria a
  # posse (5ª passada do refutador, reproduzido)
  reg="$(git -c core.fsmonitor=false -C "$core" show "refs/remotes/origin/main:${ONION_MEMBERS_REL}" 2>/dev/null)" || return 0
  [ -n "$reg" ] || return 0
  # «SELF» = a raiz é o local_path de um membro sem alvos: ela é a casa de OUTRA sessão, e o fallback não se aplica (2ª
  # passada do refutador: um membro que aponta o .git para a dona e roda `git worktree repair` entraria na lista dela)
  out="$(_onion_owner_targets "$rr" <<< "$reg")"
  [ "$out" != SELF ] || return 0
  if [ -z "$out" ]; then
    # a raiz não é um local_path: a worktree da casa (o checkout principal pelo git-common-dir)
    home="$(git -c core.fsmonitor=false -C "$rr" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"
    case "$home" in */.git) home="${home%/.git}" ;; *) return 0 ;; esac
    [ "$home" != "$rr" ] || return 0
    # a raiz tem de estar REGISTRADA como worktree da casa: o .git da raiz é escrito pela própria sessão, e apontá-lo
    # para a casa da dona herdaria as concessões dela (refutador isolado, achado 1)
    git -c core.fsmonitor=false -C "$home" worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p' \
      | awk -v q="$rr" '$0 == q { f = 1 } END { exit !f }' || return 0
    out="$(_onion_owner_targets "$home" <<< "$reg")"
  fi
  [ -n "$out" ] && [ "$out" != SELF ] || return 0
  printf '%s\n' "$out"
}
onion_adopter_owner_grants() {
  local out home lp ib p br l gd back
  out="$(onion_adopter_owner_targets "${1:-.}")"
  [ -n "$out" ] || return 0
  home="${out%%$'\n'*}"; home="${home#HOME$'\t'}"
  # NENHUM processo por repo-alvo nem por worktree: os gitdirs administrativos (<lp>/.git/worktrees/<nome>, os mesmos
  # arquivos de que o `git worktree list` sai) são lidos pelo `read` do bash. Revisão do pre-pr: um rev-parse por
  # worktree custava ~0,6 s por comando na casa com 16 worktrees.
  while IFS=$'\t' read -r lp ib; do
    [ "$lp" != HOME ] && [ "$lp" != "$home" ] && [ -d "$lp/.git/worktrees" ] || continue   # <lp> é um checkout principal
    for gd in "$lp/.git/worktrees/"*; do
      # o elo nos dois sentidos: o gitdir aponta <wt>/.git e o .git da worktree aponta de volta este gitdir (sem o elo
      # de volta, o .git trocado para o gitdir de OUTRA worktree herdaria a branch dela); o checkout principal nunca
      # entra (o .git dele é um diretório)
      back=""; l=""
      [ -f "$gd/gitdir" ] && IFS= read -r back < "$gd/gitdir" || continue
      p="${back%/.git}"
      [ "$p" != "$back" ] && [ "$p" != "$lp" ] && [ -f "$p/.git" ] && IFS= read -r l < "$p/.git" && [ "$l" = "gitdir: $gd" ] || continue
      l=""; [ -f "$gd/HEAD" ] && IFS= read -r l < "$gd/HEAD" || continue
      case "$l" in "ref: refs/heads/"?*) br="${l#ref: refs/heads/}" ;; *) continue ;; esac   # HEAD solto não entra
      [[ "$br" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]] && [ "$br" != main ] && [ "$br" != master ] && [ "$br" != "$ib" ] || continue
      printf '%s\t%s\n' "$p" "$br"
    done
  done <<< "$out"
}

# ── A PRIMEIRA WORKTREE DA DONA (SAC-1662, 2026-12-26) ────────────────────────────────────────────────────────────────
# Defeito medido: a posse registrada só vale DENTRO de uma worktree que já existe, e o `git worktree add` no checkout
# principal era negado também à dona; ela nunca abria a primeira. O maestro liberou só esse ato, para a sessão registrada.
# onion_adopter_owner_first_worktree <raiz> <comando> — sai 0 só quando o comando INTEIRO é esta forma, e 1 em tudo o mais
# (com o motivo em ONION_FW_WHY, que a mensagem do veto repete):
#   git -C <checkout principal> -c core.hooksPath=/dev/null -c core.fsmonitor=false worktree add -b <ramo novo> <destino> <ponto de partida>
#   · o texto cru casa por inteiro, com um espaço entre as palavras e um alfabeto sem aspas, variável, operador nem quebra
#     de linha: opção a mais, a menos ou fora de ordem, comando encadeado ou prefixo não casa, e o juiz de sempre nega;
#   · o par `-c` é o mesmo que a posse exige na worktree concedida: hooks e fsmonitor desligados no próprio comando;
#   · o checkout é, letra por letra, o local_path de um alvo da posse registrada, com o .git em diretório;
#   · o ramo não é, sem distinguir maiúscula, main, master, HEAD nem a integration_branch, nem tem como primeira parte
#     refs, heads, remotes, tags, origin ou o nome de um remoto do repo (o nome curto ficaria ambíguo com outra ref);
#   · o destino é <HOME>/worktrees/<nome do checkout>/<pasta> (a convenção de worktrees da casa), com a pasta começando por
#     letra ou dígito, ainda inexistente e sem link simbólico no caminho;
#   · nenhum ancestral do destino, até a raiz do disco, tem .git: ele fica fora do checkout principal e de qualquer outro;
#   · o core.hooksPath do repo não é relativo (recusa mantida além do par: na dúvida, nega).
# QUEM: a sessão aberta na casa da dona, com os subagentes dela. O hook não os distingue de propósito, como no resto da
# posse: a doutrina os trata como escritores que a dona orquestra.
# O QUE O GIT EXECUTA AO CRIAR: sem o par rodariam reference-transaction, post-index-change e post-checkout do repo; com
# ele, nenhum hook. TETO: o `filter` do repo com comando relativo roda da árvore recém-criada, isto é, do ponto de partida
# que o comando escolheu, e o par não o desliga; e a troca do destino entre este teste e o git. Conformidade, não
# fronteira, como o resto da posse.
ONION_FW_WHY=""
onion_adopter_owner_first_worktree() {
  local LC_ALL=C c="$2" re chk br lo dest lp ib="" base d r rems ok="" hp rc
  ONION_FW_WHY=""
  case "$c" in *"worktree add"*) ONION_FW_WHY="o comando não é, ao pé da letra, a forma aceita" ;; esac
  re='^git -C (/[A-Za-z0-9._/-]+) -c core\.hooksPath=/dev/null -c core\.fsmonitor=false worktree add -b ([A-Za-z0-9][A-Za-z0-9._/-]*) (/[A-Za-z0-9._/-]+) [A-Za-z0-9][A-Za-z0-9._/-]*$'
  [[ "$c" =~ $re ]] || return 1
  chk="${BASH_REMATCH[1]}"; br="${BASH_REMATCH[2]}"; dest="${BASH_REMATCH[3]}"; lo="${br,,}"
  while IFS=$'\t' read -r lp ib; do
    [ "$lp" != HOME ] || continue
    [ "$lp" = "$chk" ] || continue
    [ -d "$lp/.git" ] || continue
    ok=1; break
  done <<< "$(onion_adopter_owner_targets "${1:-.}")"
  ONION_FW_WHY="o registro lido não dá a esta sessão a posse desse checkout principal"
  [ -n "$ok" ] || return 1
  ONION_FW_WHY="o ramo é protegido"
  case "$lo" in main|master|head|"${ib,,}") return 1 ;; esac
  ONION_FW_WHY="o ramo começa pelo nome de um remoto ou de uma família de refs"
  case "$lo" in refs/*|heads/*|remotes/*|tags/*|origin/*) return 1 ;; esac
  rems="$(git -c core.fsmonitor=false -C "$chk" remote 2>/dev/null)" || return 1
  while IFS= read -r r; do
    [ -n "$r" ] || continue
    case "$lo" in "${r,,}"|"${r,,}"/*) return 1 ;; esac
  done <<< "$rems"
  ONION_FW_WHY="a pasta de destino tem de começar por letra ou dígito"
  [[ "${dest##*/}" =~ ^[A-Za-z0-9] ]] || return 1
  ONION_FW_WHY="o destino não é uma pasta direta de <HOME>/worktrees/${chk##*/}, ou passa por link simbólico"
  [ -n "${HOME:-}" ] || return 1
  base="$(realpath -m -- "$HOME" 2>/dev/null)/worktrees/${chk##*/}"
  [ "$dest" = "${base}/${dest##*/}" ] || return 1
  [ "$(realpath -m -- "$dest" 2>/dev/null)" = "$dest" ] || return 1
  ONION_FW_WHY="o destino já existe"
  [ ! -e "$dest" ] || return 1
  d="${dest%/*}"
  while :; do
    ONION_FW_WHY="há um .git em ${d:-/}, acima do destino"
    [ ! -e "$d/.git" ] && [ ! -L "$d/.git" ] || return 1
    [ -n "$d" ] || break
    d="${d%/*}"
  done
  ONION_FW_WHY="o core.hooksPath desse repo é relativo ou não se leu; a criação fica com o maestro"
  hp="$(git -c core.fsmonitor=false -C "$chk" config --type=path --get core.hooksPath 2>/dev/null)"; rc=$?
  case "$rc:$hp" in 1:|0:/*) ONION_FW_WHY=""; return 0 ;; esac
  return 1
}

# _onion_adopter_file_grants <raiz> [repos] — as concessões por LINHA (owner-grants.tsv), ainda no prazo. O caminho
# quente (nenhum arquivo de concessão) não abre processo: o teste do arquivo vem antes de qualquer realpath ou git.
_onion_adopter_file_grants() {
  local root rr r g today maxd k w t b e _rest rc wc wt main gd cur hp
  root="${1:-.}"
  local repos="${2-__ONION_UNSET__}"
  [ "$repos" = __ONION_UNSET__ ] && repos="$(onion_adopter_repos "$root")"
  rr=""
  while IFS= read -r r; do
    [ -n "$r" ] && [ -f "${r}/${ONION_OWNER_GRANTS_REL}" ] || continue
    [ -n "$rr" ] || { rr="$(realpath -m -- "$root" 2>/dev/null)" || return 0; today="$(date -u +%F)"; maxd="$(date -u -d "+${ONION_OWNER_GRANT_MAX_DAYS} days" +%F)"; }
    r="$(realpath -m -- "$r" 2>/dev/null)" || continue
    [ "$r" = "$rr" ] && continue
    g="${r}/${ONION_OWNER_GRANTS_REL}"
    rc=""; main=""
    while IFS=$'\t' read -r k w t b e _rest || [ -n "$k" ]; do
      e="${e%$'\r'}"; _rest="${_rest%$'\r'}"
      [[ "$b" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]] && [ "$b" != main ] && [ "$b" != master ] || continue
      [ "$k" = grant ] || continue
      case "$w" in "~/"*) w="${HOME}/${w#"~/"}" ;; esac
      case "$t" in "~/"*) t="${HOME}/${t#"~/"}" ;; esac
      [[ "$w" == /* && "$t" == /* ]] || continue
      [ "$(realpath -m -- "$w" 2>/dev/null)" = "$rr" ] || continue
      # a data é REAL (o date a reconhece e devolve a mesma), não passou e não vai além do teto
      [[ "$e" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [ "$(date -u -d "$e" +%F 2>/dev/null)" = "$e" ] || continue
      [[ ! "$today" > "$e" ]] && [[ ! "$e" > "$maxd" ]] || continue
      t="$(realpath -m -- "$t" 2>/dev/null)"; [ -d "$t" ] || continue
      [ -n "$rc" ] || rc="$(_onion_common "$r")"
      wc="$(_onion_common "$t")"; [ -n "$rc" ] && [ "$wc" = "$rc" ] || continue
      wt="$(git -c core.fsmonitor=false -C "$t" rev-parse --show-toplevel 2>/dev/null)"
      # o checkout principal REAL do dono é a 1ª worktree do repo, não o caminho registrado (que pode ser uma worktree)
      [ -n "$main" ] || main="$(git -c core.fsmonitor=false -C "$r" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p' | xargs -r realpath -m -- 2>/dev/null)"
      [ -n "$wt" ] && [ "$(realpath -m -- "$wt")" = "$t" ] && [ "$t" != "$r" ] && [ -n "$main" ] && [ "$t" != "$main" ] || continue
      gd="$(git -c core.fsmonitor=false -C "$t" rev-parse --path-format=absolute --git-dir 2>/dev/null | xargs -r realpath -m -- 2>/dev/null)"
      case "$gd" in "${rc}/worktrees/"?*) : ;; *) continue ;; esac
      cur="$(git -c core.fsmonitor=false -C "$t" symbolic-ref -q --short HEAD 2>/dev/null)"
      [ "$cur" = "$b" ] || continue
      printf '%s\t%s\n' "$t" "$b"
    done < "$g"
  done <<< "$repos"
}

# onion_adopter_allows <raiz> — os caminhos `allow` do arquivo local e as worktrees concedidas pelo dono (no prazo)
# (o 2º argumento, opcional, é a lista de repos já calculada pelo chamador: o caminho quente não a refaz)
onion_adopter_allows() {
  if [ $# -ge 2 ]; then { _onion_adopter_tsv "${1:-.}" allow; onion_adopter_grants "${1:-.}" "$2" | cut -f1; } | awk 'NF && !seen[$0]++'
  else { _onion_adopter_tsv "${1:-.}" allow; onion_adopter_grants "${1:-.}" | cut -f1; } | awk 'NF && !seen[$0]++'; fi
}
