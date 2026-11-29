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
# é registrado (o veto de repo alheio cala para ele). Caminho com espaço não se declara.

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
onion_adopter_core() {
  local root="${1:-.}" c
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
# onion_adopter_grants <raiz> [repos] — as worktrees concedidas a esta raiz e ainda no prazo, uma por linha. O caminho
# quente (nenhum arquivo de concessão) não abre processo: o teste do arquivo vem antes de qualquer realpath ou git.
onion_adopter_grants() {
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
      # (5ª passada do refutador) o diretório de hooks EFETIVO da worktree não pode cair dentro dela: com um
      # core.hooksPath relativo (o core usa `.githooks`), o commit liberado rodaria o hook que o escritor escreveu ali,
      # e o reference-transaction roda em todo update de ref, sem --no-verify. O dono concede com hooksPath absoluto.
      hp="$(git -c core.fsmonitor=false -C "$t" rev-parse --path-format=absolute --git-path hooks 2>/dev/null | xargs -r realpath -m -- 2>/dev/null)"
      case "$hp" in ""|"$t"|"$t"/*) continue ;; esac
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
