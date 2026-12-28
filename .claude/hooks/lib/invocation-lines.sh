#!/usr/bin/env bash
# lib dos vetos PreToolUse — reduz a string do modelo a LINHAS DE INVOCAÇÃO julgáveis.
# Sourced por pretooluse-protect-main.sh e pretooluse-merge-gate.sh; nunca executado só.
#
# ── POR QUE ESTA É A 2ª FORMA DA LIB ───────────────────────────────────────────────────────────
# A 1ª (auditoria D_AUDITAR_GATES_TEXTUAIS, 2026-09-02) normalizava com sed: partia por operador e
# tirava invólucros de uma lista. Em 2026-10-05 o juiz do radar E3 mediu QUINZE formas que ainda
# escapavam dos dois vetos com rc=0 — a pior, o force-push `git push origin +main`, num repo cujo
# host NÃO protege a main (403). O estudo achou mais (heredoc SEM aspas com `$(gh pr merge 1)` no
# corpo EXECUTA o merge; o sed partia texto ENTRE ASPAS no `;`, vetando string literal), e o Elenxo
# da forja achou outras quinze na 1ª versão desta reescrita — quatro delas NOVAS (`#` no meio da
# palavra lido como comentário; `cd` para uma worktree do MESMO remoto isentando o push; `time -p`;
# `$X` sem word-splitting). A lista de formas barradas era menor que a língua do shell: a guarda por
# lista falhando pelo VOCABULÁRIO ([[guarda-por-lista-falha-pelo-vocabulario]]). A 2ª passada do Elenxo
# reprovou de novo, e o achado central não era de vocabulário mas de LUGAR: a lib julgava a partir da raiz
# (`CLAUDE_PROJECT_DIR`) quando o comando roda no `cwd` do JSON — numa worktree de agente, outra branch — e
# isentava "outro projeto" pelo `origin` do diretório em vez do DESTINO do push. A 3ª reprovou a ISENÇÃO
# inteira — o único ramo que faz um veto deixar de vetar: ela isentava por AUSÊNCIA de prova de "nosso"
# (caminho local, remoto com `/`, `cd` não seguido). Agora isenta só com PROVA de estrangeiro.
#
# ── O ESTUDO QUE DECIDIU A FORMA (grafo guard-vetos-por-tokens-2026-10) ─────────────────────────
#  · O Claude Code 2.1.289 analisa comando com tree-sitter e mantém ~145 motivos de RECUSA: o que
#    ele não prova, ele não supõe. Daqui vem a filosofia e o subconjunto do catálogo que importa.
#  · bashlex e tree-sitter-bash NÃO estão instalados aqui nem no CI; um hook que falha fechado sem a
#    dependência travaria a sessão. O `shlex` é da stdlib: o único tokenizador real em todo lugar.
#
# ── O QUE FAZ ──────────────────────────────────────────────────────────────────────────────────
#  0. o comando chega ao Python por DESCRITOR, nunca por argv (argv de 128 KiB+ estoura com E2BIG e o
#     fallback vetaria texto honesto);
#  1. heredoc (opener achado FORA de aspas; delimitador com aspas/`\` = inerte): COM aspas o corpo sai;
#     SEM aspas só as substituições dele sobrevivem; se quem LÊ o heredoc é um SHELL, o corpo é código;
#  2. pré-passadas que respeitam aspas: continuação de linha `\<LF>`; comentário só quando `#` ABRE
#     palavra (no meio, `x#` é texto, como no bash); ANSI-C `$'…'` decodificado; redirecionamento de fd;
#  3. substituições `$(…)`/crase extraídas com scanner que entende aspas e aninhamento;
#  4. shlex parte por `;` `&` `&&` `|` `||` `(` `)` e quebra de linha, e tira as aspas;
#  5. atribuições LITERAIS (`B=main`, `export/declare/local/readonly B=main`, `printf -v B main`) são
#     lembradas; `$X` cujo valor tem espaço é re-partido (word-splitting);
#  6. redirecionamentos, palavras-chave, atribuições e INVÓLUCROS saem (`time -p`, `exec -a x`,
#     `env -S 'cmd'` re-analisado); `sh -c STR` e `bash <<< STR` são re-analisados;
#  7. o diretório inicial é o `cwd` do JSON do hook (ONION_CWD); `cd <literal>` muda o diretório julgado com ESCOPO (`( )`, `$( )`, `sh -c` não vazam) e só quando
#     é INCONDICIONAL e o diretório existe; `pushd`, `cd $X`, `CDPATH=` voltam à raiz (fechado);
#  8. ISENÇÃO só com PROVA de estrangeiro. Push: o destino (`git remote get-url --push`, ou a URL literal)
#     é URL de REDE com slug fora de todos os remotos da raiz; caminho local nunca; `insteadOf` ou remoto
#     por `-c` cancelam; `cd` não seguido = diretório DESCONHECIDO. `gh`: só fora do nosso diretório, e
#     todo repo nomeado (`-R`, `GH_REPO`, URL, `o/r#N`, `repos/o/r`) estrangeiro; API sem slug e GraphQL
#     nunca; `gh` que nomeia o NOSSO repo (`set-default`, `checkout <URL>`) cancela as isenções seguintes;
#  9. `git push` CANÔNICO: `+ref`, `-f` e `--force` → `--force`; só lease → `--force-with-lease`; destino normalizado (`refs/heads/`,
#     `heads/` saem); `HEAD`, `@` e push SEM refspec viram a branch ATUAL — ou o que a CONFIG manda
#     (`remote.<r>.push/mirror`, `push.default=upstream|matching`, também via `-c` e `git config` na
#     string); `--mirror/--all` e `:` → `main`; `send-pack` e `subtree push` são push; `gh` perde
#     `-R/--repo`; `gh api` ganha `--method` efetivo (pflag colado: `-XPUT`, `-fk=v`);
# 10. o que NÃO se prova vira `__ONION_UNANALYZABLE__ merge=M main=N :: <texto>` — o hook decide
#     FECHADO pela forma (merge, ou push que pode tocar a main).
#
# MEDIDO CONTRA O USO REAL (2026-10-05, antes da 2ª passada): os 22.662 comandos Bash únicos de 2.964 transcripts deste repo
# (sessões principais E subagentes), reexecutados contra os hooks antigos e os novos: zero falso
# positivo novo que sobreviva à branch neutra (os vetos novos restantes vêm todos da "branch atual = main"
# no disco de HOJE — corretos hoje), quatro antigos curados. A bancada liga ONION_INVOCATION_STRICT=1 para
# ver bug interno que as camadas absorveriam.
#
# FRONTEIRA DECLARADA (o que continua CONFIANÇA-NO-MODELO, por desenho): script em ARQUIVO
# (`bash x.sh`, `source x`, `curl … | bash`), função/alias definidos FORA da string, variável vinda de
# FORA da string, subprocess de outra linguagem, git/gh chamado por outro programa, `url.*.pushInsteadOf`
# e config global/de sistema. Lista completa no nó C_TETO_FRONTEIRA_DO_QUE_O_HOOK_VE.
# FUNÇÃO DA STRING (SAC-148, 2026-10-15): a chamada é EMULADA (corpo re-julgado com `$1`/`$@`/`$*` trocados pelos
# argumentos literais e com o stdin da chamada), `bash -c '<texto>' a0 a1` dá os posicionais ao texto, e `alias`
# da própria string vira o texto dele. A ordem e o escopo NÃO se modelam, e por isso erram para vetar: toda
# definição do nome conta (redefinição, `if`, subshell), e a função não esconde o programa homônimo (`gh(){ :; }`
# depois de `gh pr merge` segue vetando). Teto de 256 chamadas emuladas por comando. Não emula: `shift`/`set --`
# (fecha se o texto tem a forma guardada), `$(…)` dentro do corpo (julgado só na definição), `getopts`, e laço
# sobre os argumentos fora de função.
# DESTINO PELA CONFIG (SAC-1210, 2026-12-16): o push sem refspec ou só com a origem, a gravação de config e o fetch se julgam pela
# config real do repo (bloco «O DESTINO EFETIVO»). O critério é a PROVA: config que não se lê (git ausente, erro, teto de tempo),
# remoto, refspec ou opção que o juiz não resolve, e config gravada na mesma string recusam, com a causa; no fetch, só passa para
# `origin/<produção>` o `refs/heads/<produção>` do próprio origin (outro destino por extenso passa). O `cd` que pode falhar ou não
# rodar vale pelas DUAS pastas: o push se julga na nova e na atual (bloco «ONDE O GIT PODE RODAR»); só o `&&` e a condição do
# `if`/`while` provam que ele rodou (`|| exit` e `set -e` não: 3ª passada). Pasta só conhecida em runtime:
# o destino por extenso passa, o que depende da branch de lá recusa, e a config que vale é a da casa.
# Limites, por classe. Não vê: o que um comando ANTERIOR já mudou na identidade do origin ou no transporte; a config de OUTRO repo
# cuja pasta só se conhece em runtime; o que só se conhece em runtime sem nada literal que o denuncie; a escrita de ref que não é
# push nem fetch. Recusa a mais: origem do refspec só conhecida em runtime, ainda que o destino seja literal; e remoto-espelho ou
# config ilegível, que recusam também a forma com o destino por extenso; e o `cd` ligado ao push por `|| exit` ou `set -e`.
# O inventário fica nos cards do SAC-1210.
# RAMO DE PRODUÇÃO (2026-10-12): `main` sempre, mais `gitflow.branch.master` OU a branch padrão LOCAL dos
# remotos (`refs/remotes/*/HEAD`), ou `master` sem fonte nenhuma. Não vê: `origin/HEAD` defasado do host
# (`git remote set-head origin -a` o atualiza), produção com outro nome sem nenhuma das fontes, e o padrão
# de um repo empurrado por URL. Teto no grafo guard-protected-branch-2026-10.

# ── SEM python3: os dois vetos abriam por DENTRO (fix/vetos-fail-closed, 2026-10-11) ────────────
# Os hooks liam o JSON com python3; sem ele o comando saía VAZIO e o hook dava exit 0 antes de chegar
# aqui. O `onFailure: block` não cobre exit 0. Medido com PATH sem python3: `git push --force origin
# main` e `gh pr merge 1` passavam com rc 0 nos dois vetos. As duas funções abaixo são o modo degradado.

# onion_json_string_field <campo> — lê o JSON da entrada padrão e imprime o 1º valor STRING do campo,
# desescapado o bastante para julgar a forma (\\ \" \n \t \r \/). rc 1 quando o campo não aparece.
# Aproximação declarada: `\uXXXX` fica literal (o recorte abaixo o trata como construção dinâmica) e, com a
# chave repetida, vale a 1ª (o python valeria a última; o Claude Code não gera chave repetida).
# Linear: grep -oE de DFA e um awk só. A 1ª redação desescapava com `${v//…}` do bash, que a passada
# adversarial mediu quadrático com muitos escapes (41 s a 1 MB de `\"`); o awk faz 1 MB em menos de 1 s.
onion_json_string_field() {
  local pat
  pat='"'"$1"'"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"'
  grep -oE "$pat" | head -n1 | awk 'BEGIN { RS = "\002"; found = 0 }
    { found = 1; v = $0; sub(/\n$/, "", v); sub(/^[^:]*:[[:space:]]*"/, "", v); sub(/"$/, "", v)
      gsub(/\\\\/, "\001", v); gsub(/\\"/, "\"", v); gsub(/\\n/, "\n", v); gsub(/\\t/, "\t", v)
      gsub(/\\r/, "\r", v); gsub(/\\\//, "/", v); gsub(/\001/, "\\", v)
      printf "%s", v }
    END { exit found ? 0 : 1 }'
}

# onion_nopy_touches <force-main|merge-gate> <texto> — rc 0 quando, SEM tokenizador, o texto PODE tocar
# o objeto do veto (o hook então fecha); rc 1 quando não pode (passa). O recorte foi medido nos 31.183
# comandos Bash únicos dos transcripts do core (2026-10-11): fechar pela forma da lib inteira barraria
# 4,36% (o `gh api` de leitura é 853 deles). Este recorte fecha 2,12% no protect-main e 5,71% no merge-gate:
# a 1ª redação fechava 0,38% e 2,75%, e as duas regras abaixo (aspas e dinâmica), que a passada adversarial
# exigiu por fail-open medido, custaram a diferença — no modo degradado, fechar a mais é o lado certo do erro.
# O push do merge-gate não foi afinado por marca de main/HEAD/push nu: cobriria 445 dos 502 e abriria espaço
# para fail-open.
#  · antes de casar, aspas e `\` saem do texto: o shell junta `pu''sh` e `p\ush` em `push`, e o regex
#    tem de ver o que o shell vê (fail-open medido pela passada adversarial);
#  · construção DINÂMICA (`$`, crase, xargs, eval, `\u00..` no JSON) com git/gh e uma palavra do objeto em
#    qualquer lugar fecha: `R=merge; gh api …/$R` e `printf 'push…' | xargs git` não se provam sem tokenizador;
#  · no protect-main a marca de force é procurada no MESMO segmento do push (`rm -rf x && git push` passa).
onion_nopy_touches() {
  local kind="$1" t a='[^[:alnum:]_]' seg='[^;&|]*' dyn kw
  t=$(printf '%s' "$2" | tr -d "\"'\\\\")
  local push="(^|${a})git(${a}${seg})?${a}(push|send-pack)(${a}|\$)"
  dyn=0
  if grep -qE '\$|`|(^|[^[:alnum:]_])(xargs|eval)([^[:alnum:]_]|$)|\\u00[2-7]' <<< "$2" \
     && grep -qE "(^|${a})(git|gh)(${a}|\$)" <<< "$t"; then dyn=1; fi
  case "$kind" in
    force-main)
      [ "$dyn" = 1 ] && grep -qE 'push|send-pack' <<< "$t" && return 0
      local _segs; _segs="$(printf '%s' "$t" | tr ';&|' '\n\n\n' | grep -E "$push" || true)"
      grep -qE -- '--force|--mi|(^|[[:space:]])-[[:alnum:]]*f[[:alnum:]]*([[:space:]]|$)|[[:space:]:]\+[^[:space:]]' <<< "$_segs"
      ;;
    merge-gate)
      kw='push|send-pack|merge|graphql|contents|git/refs|sync'
      [ "$dyn" = 1 ] && grep -qE "$kw" <<< "$t" && return 0
      grep -qE "$push|mergePullRequest|(^|${a})gh(${a}${seg})?${a}merge(${a}|\$)|(^|${a})gh(${a}${seg})?${a}api(${a}${seg})?(merge|contents|git/refs|graphql)|(^|${a})gh(${a}${seg})?${a}repo${a}${seg}sync(${a}|\$)" <<< "$t"
      ;;
    *) return 0 ;;
  esac
}

# onion_protected_branches <dir> — os ramos de PRODUÇÃO do repo, um por linha: `main` sempre, mais
# `gitflow.branch.master`/`.main` OU, sem ela, a branch padrão de cada remoto (`refs/remotes/*/HEAD`); sem nenhuma
# fonte, `master` por convenção. Espelho bash de `protected_branches` do tokenizador (Q_VETO_DE_FORCE_
# PUSH_SO_PROTEGE_O_LITERAL_MAIN, 2026-10-12): os hooks o usam no fallback de push NU sentado no ramo.
onion_protected_branches() {
  local d="${1:-.}" k v found=0 heads
  echo main
  for k in gitflow.branch.master gitflow.branch.main; do
    v="$(git -C "$d" config --get "$k" 2>/dev/null || true)"
    if [ -n "$v" ]; then echo "${v#refs/heads/}"; found=1; fi
  done
  # o gitflow nomeia a produção e tem precedência sobre a branch padrão do remoto (que num gitflow é a develop)
  if [ "$found" = 0 ]; then
    heads="$(git -C "$d" for-each-ref --format='%(symref)' 'refs/remotes/*/HEAD' 2>/dev/null \
      | sed -nE 's#^refs/remotes/[^/]+/(.+)$#\1#p' || true)"
    if [ -n "$heads" ]; then printf '%s\n' "$heads"; found=1; fi
  fi
  [ "$found" = 1 ] || echo master
}

# onion_on_protected_branch <dir> — rc 0 quando a branch ATUAL do diretório é um ramo de produção.
onion_on_protected_branch() {
  # a lista vai para variável ANTES do `grep -q`: no pipe direto, sob pipefail, o grep que fecha cedo
  # devolveria o SIGPIPE do produtor como rc (a classe pipefail-epipe-early-closer)
  local cur list
  cur="$(git -C "${1:-.}" branch --show-current 2>/dev/null || true)"
  [ -n "$cur" ] || return 1
  list="$(onion_protected_branches "${1:-.}")"
  grep -qxiF -- "$cur" <<< "$list"
}

onion_invocation_lines() {
  local cmd="$1" root
  root="$(cd "${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}" 2>/dev/null && pwd -P)"
  # Python AUSENTE ou morto: só fecha se o texto tem a FORMA do que os vetos guardam — senão todo
  # comando da sessão seria vetado por falta de motor.
  ONION_ROOT="$root" ONION_CWD="${ONION_CWD:-$PWD}" python3 -I /dev/fd/4 3<<<"$cmd" 4<<'ONION_TOKENIZER_PY' 2>/dev/null \
    || { grep -qE 'mergePullRequest|(^|[^[:alnum:]_])gh([^[:alnum:]_][^;&|]*)?[^[:alnum:]_](merge|api)([^[:alnum:]_]|$)|(^|[^[:alnum:]_])git([^[:alnum:]_][^;&|]*)?[^[:alnum:]_]push([^[:alnum:]_]|$)' <<< "$cmd" \
         && printf '__ONION_UNANALYZABLE__ merge=1 main=1 :: %s%s\n' "$(printf '%s' "$cmd" | tr '\n' ' ' | cut -c1-400)" "$(grep -qE '(^|[^[:alnum:]_])push([^[:alnum:]_]|$)' <<< "$cmd" && printf ' [push]')"; }
import fnmatch, os, re, shlex, subprocess, sys, codecs

ROOT = os.environ.get("ONION_ROOT", "")
# o diretório ONDE o comando roda (campo `cwd` do JSON do hook). A raiz (`CLAUDE_PROJECT_DIR`) só dá a
# IDENTIDADE do projeto: numa worktree de agente ela está noutra branch (Elenxo, 2ª passada, B2).
JCWD = os.path.realpath(os.environ.get("ONION_CWD") or os.getcwd())
SUBST = "__ONION_SUBST__"
PSUBST = "__ONION_PSUBST__"     # `<(…)`/`>(…)` — distinto de `$(…)` (falso positivo de 2026-10-05)
PSUBST_TEXTS = []
OUT = []
ASSIGN = {}                      # atribuições literais vistas na própria string
TAINTED = set()                  # variáveis cujo valor é uma substituição que calcula a branch PADRÃO
SUBST_DEFAULT = "__ONION_SUBST__D"   # marcador da substituição que calcula a branch PADRÃO (que é a main)
SUBST_TOP = "__ONION_SUBST__@TOP@"    # `$(git rev-parse --show-toplevel)`: resolve-se no diretório julgado (SAC-1210)
SUBST_CUR = "__ONION_SUBST__@CUR@"    # `$(git branch --show-current)` e `$(git rev-parse --abbrev-ref HEAD)`: idem
TOP_RE = re.compile(r"^\s*git\s+rev-parse\s+--show-toplevel\s*(2>\s*/dev/null\s*)?$")
CUR_RE = re.compile(r"^\s*git\s+(branch\s+--show-current|rev-parse\s+--abbrev-ref\s+(HEAD|@))\s*(2>\s*/dev/null\s*)?$")
UNKNOWN = "__ONION_UNKNOWN_DIR__"    # `cd` que o analisador não segue: diretório DESCONHECIDO, nunca isento
CHDIR_KEY = "__ONION_CHDIR__"        # chave do `env` de prefixo com os `env -C D` da linha, na ordem (não é nome de variável)
LAST_CFG = [{}]                  # config de `-c` do último git analisado (decide a isenção pelo destino)
GH_SETDEFAULT = [False]          # `gh repo set-default` na string: o repositório do gh deixa de ser o do diretório
DEFAULT_RE = re.compile(r"symbolic-ref|origin/HEAD|defaultBranchRef|default_branch|init\.defaultBranch")
CWD = [None]                     # pilha do diretório julgado; None = a raiz do projeto
MOAT = False                     # juiz do MOAT por alvo (moat-judge.py), ligado só pelo pretooluse-moat-gate.sh
# ESPELHO DO DENY (SAC-551, 2026-11-25): o pretooluse-deny-mirror.sh liga ONION_DENY_MIRROR=1 e a lib passa a emitir também
# as linhas `rm` (as outras guardas não as pedem, e a saída delas segue idêntica sem a variável)
MIRROR = os.environ.get("ONION_DENY_MIRROR") == "1"
# DIRETÓRIO DE CADA GIT (SAC-666, 2026-12-03): o pretooluse-destructive-git-guard.sh liga ONION_GIT_DIRS=1 e a lib emite, para
# TODA invocação de git, `__ONION_GITDIR__ <dir> :: <palavras>` com o repositório que ela opera (`-C`, `cd` seguido,
# `--git-dir`/`GIT_DIR`); `cd` não seguido (falhou, dinâmico, condicional) dá `__ONION_UNKNOWN_DIR__`. No fim da análise
# completa sai `__ONION_GITDIR_OK__`: sem ele o hook julga o texto cru. Sem a variável as outras guardas veem o mesmo de sempre.
GITDIRS = os.environ.get("ONION_GIT_DIRS") == "1"
# FUNÇÃO DEFINIDA NA PRÓPRIA STRING (SAC-148, 2026-10-15): `run(){ bash -c "$1"; }; run "<comando>"` passava os
# vetos com rc 0 — o corpo era julgado na DEFINIÇÃO, com `$1` dinâmico, e a CHAMADA era um comando desconhecido
# com texto inerte como argumento. Agora o corpo é guardado e, a cada chamada, re-julgado com os parâmetros
# posicionais substituídos pelos argumentos LITERAIS da chamada — a mesma emulação que `bash -c` já tinha para o
# texto, estendida ao `$1`/`$@`/`$*`. Nome → tokens do corpo, ou None quando o corpo não se lê (`f() ( … )`).
FUNCS = {}                       # nome → LISTA de corpos (toda redefinição conta: a chamada emula todas)
CALLS = []                       # pilha das chamadas de função em emulação: o texto que ENTROU pelos argumentos
CALL_BUDGET = [256]              # teto de chamadas emuladas por comando (fan-out exponencial é negação de serviço)
ALIASES = {}                     # `alias nome='texto'` visto na própria string: o nome vira o texto
# só em posição de COMANDO a chave abre/fecha grupo e a definição de função começa (o `}` de `echo "}"` é palavra)
CMD_START = {"then", "do", "else", "elif", "{", "}", "!", "time"}
POSITIONAL = re.compile(r"\$\{([0-9]+|[@*#])\}|\$([0-9@*#])")

KEYWORDS = {"if", "then", "else", "elif", "fi", "do", "done", "while", "until", "!", "{", "}",
            "case", "esac", "coproc"}
SIMPLE_WRAPPERS = {"command", "nohup", "builtin", "setsid", "unbuffer", "chronic", "noglob", "time"}
WRAPPER_ARG_OPTS = {             # invólucro -> opções que CONSOMEM o argumento seguinte
    "sudo": {"-u", "-g", "-h", "-p", "-C", "-D", "-r", "-t", "-T", "-U", "--user", "--group"},
    "doas": {"-u", "-C"},
    "env": {"-u", "-C", "--unset", "--chdir"},
    "exec": {"-a"},
    "nice": {"-n", "--adjustment"},
    "ionice": {"-c", "-n", "-p", "--class", "--classdata"},
    "stdbuf": {"-i", "-o", "-e"},
    "timeout": {"-s", "-k", "--signal", "--kill-after"},
    "runuser": {"-u", "-g", "-G", "--user", "--group", "--supp-group", "-s", "--shell", "-w", "--whitelist-environment"},
}
DECLARERS = {"export", "declare", "local", "readonly", "typeset"}
SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
# programas que EXECUTAM outro comando recebido como argumento ou como texto: o que vem depois deles
# é código. Achados pelo Elenxo da forja (`watch gh pr merge 1`, `flock l gh …`, `su -c '…'` …).
RUNNERS = {"watch", "flock", "chrt", "taskset", "strace", "ltrace", "systemd-run", "parallel", "su",
           "script", "trap", "perl", "python", "python3", "ruby", "node", "make", "busybox", "fakeroot",
           "unshare", "nsenter", "firejail", "proot", "ssh", "tmux", "screen", "at", "batch", "crontab"}
TEXT_SINKS = {"echo", "printf", "grep", "egrep", "fgrep", "rg", "ugrep", "cat", "less", "head", "tail",
              "sed", "awk", "wc", "sort", "uniq", "cut", "tr", "jq", "yq", "tee", "diff", "comm", "column",
              "fold", "fmt", "nl", "rev", "printenv", "true", "false", ":", "test", "["}
DYNAMIC = re.compile(r"[$`]|" + SUBST + "|" + PSUBST)
REDIR = re.compile(r"^(\d*|&)(>>?|<|>\|)(.*)$")


class Unanalyzable(Exception):
    pass


# ── helpers de repositório ─────────────────────────────────────────────────────────────────────
_GIT_CACHE = {}


WT_NEW = {}                      # worktree que a própria string cria: caminho → (repositório, branch)


def new_worktree(path):
    """A worktree criada na string que contém `path`, ou None. Ela ainda não existe no disco: lê-se o repositório dela."""
    for w in WT_NEW:
        if path and (path == w or path.startswith(w + "/")):
            return w
    return None


def run_git(args, cwd=None):
    """-> (rc, saída, causa). rc None = o git não respondeu (ausente, teto de 5 s). Byte que não é UTF-8 se lê como está:
    a decodificação estrita levantava exceção e a leitura que FALHOU virava leitura VAZIA (SAC-1210, refutador)."""
    if WT_NEW and len(args) > 1 and args[0] == "-C" and new_worktree(args[1]):
        args = ["-C", WT_NEW[new_worktree(args[1])][0]] + args[2:]
    key = (tuple(args), cwd)
    if key not in _GIT_CACHE:
        try:
            r = subprocess.run(["git"] + args, cwd=cwd, capture_output=True, timeout=5)
            _GIT_CACHE[key] = (r.returncode, r.stdout.decode("utf-8", "surrogateescape"),
                               " ".join(r.stderr.decode("utf-8", "replace").split())[:160])
        except Exception as e:
            _GIT_CACHE[key] = (None, "", "o git passou de 5 s" if isinstance(e, subprocess.TimeoutExpired) else type(e).__name__)
    return _GIT_CACHE[key]


def _git(args, cwd=None):
    """git com CACHE: a mesma pergunta se repetia até 22 vezes num `git push` nu (Elenxo, 3ª passada)."""
    return "" if UNKNOWN in args else run_git(args, cwd)[1].strip()


def _slug(url):
    u = re.sub(r"\.git/?$", "", url.strip().rstrip("/"))
    m = re.search(r"[:/]([^/:]+/[^/:]+)$", u)
    return (m.group(1) if m else u).lower()


def same_project(path):
    """`path` está no MESMO projeto que a raiz? Mesmo git-common-dir (worktree), ou mesmo remoto
    `origin` (clone). A 1ª versão comparava só o toplevel, e uma worktree `agent-*` desta casa
    contava como "outro repo" — o push dela isentado mexia na MESMA main (Elenxo, 2026-10-05)."""
    if not path or not ROOT:
        return True
    top = _git(["-C", path, "rev-parse", "--show-toplevel"])
    if not top:
        return True                              # não é repo: truque de invólucro, segue vetado
    if os.path.realpath(top) == os.path.realpath(ROOT):
        return True
    cd_a = _git(["-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"])
    cd_b = _git(["-C", ROOT, "rev-parse", "--path-format=absolute", "--git-common-dir"])
    if cd_a and cd_b and os.path.realpath(cd_a) == os.path.realpath(cd_b):
        return True
    ua = _git(["-C", path, "config", "--get", "remote.origin.url"])
    ub = _git(["-C", ROOT, "config", "--get", "remote.origin.url"])
    if not ua or not ub:
        return True                              # sem os dois remotos não se PROVA que é outro projeto
    for u in (ua,):                              # clone cujo origin é o caminho da raiz (ou do .git dela)
        if not re.match(r"^[a-z]+://|^[^/]+@", u):
            up = os.path.realpath(u if os.path.isabs(u) else os.path.join(top, u))
            if up in (os.path.realpath(ROOT), os.path.realpath(os.path.join(ROOT, ".git"))):
                return True
    return _slug(ua) == _slug(ub)


def current_branch(path):
    if path == UNKNOWN:
        return "__UNKNOWN__"
    if new_worktree(path):
        return WT_NEW[new_worktree(path)][1]
    rc, out, _ = run_git(["-C", path or JCWD, "branch", "--show-current"])
    return "__UNKNOWN__" if rc is None else out.strip()    # o git que não respondeu não diz que a branch é outra


_PROT = {}


def protected_branches(path):
    """Ramos de PRODUÇÃO do repo onde o comando roda: `main` SEMPRE, mais o resolvido — config do
    gitflow (`gitflow.branch.master`/`.main`) OU, sem ela, a branch padrão de cada remoto
    (`refs/remotes/*/HEAD`). Sem nenhuma das duas fontes, `master` entra por convenção (fechado). A 1ª forma dos vetos só via
    `main` literal: num adotante gitflow cuja produção é `master`, `git push origin +master` saía rc=0
    (Q_VETO_DE_FORCE_PUSH_SO_PROTEGE_O_LITERAL_MAIN, medido em 2026-10-05). A linha canônica segue
    escrevendo `main` como o NOME do ramo protegido — os hooks julgam esse token. Espelho em bash:
    `onion_protected_branches` (paridade cobrada pela bancada)."""
    base = path or JCWD
    if base == UNKNOWN:
        return frozenset({"main", "master"})
    if base not in _PROT:
        s, resolved = {"main"}, False
        for key in ("gitflow.branch.master", "gitflow.branch.main"):
            v = re.sub(r"^refs/heads/", "", (repo_cfg(base).get(key) or [""])[-1])
            if v:
                s.add(v); resolved = True
        # o gitflow NOMEIA a produção e tem precedência: a branch padrão do remoto num gitflow costuma ser a
        # `develop` (medido num adotante: origin/HEAD→develop, gitflow.branch.master=master) — somá-la
        # vetaria o force-push da integração, que hoje passa e não é a produção
        heads = "" if resolved else _git(["-C", base, "for-each-ref", "--format=%(symref)", "refs/remotes/*/HEAD"])
        for ref in heads.split("\n"):
            v = re.sub(r"^refs/remotes/[^/]+/", "", ref.strip()) if ref.strip().startswith("refs/remotes/") else ""
            if v:
                s.add(v); resolved = True
        if not resolved:
            s.add("master")
        _PROT[base] = frozenset(s)
    return _PROT[base]


_OUR = {}


def our_slug():
    if "s" not in _OUR:
        u = _git(["-C", ROOT, "config", "--get", "remote.origin.url"]) if ROOT else ""
        _OUR["s"] = _slug(u) if u else ""
    return _OUR["s"]


def our_slugs():
    """Slugs de TODOS os remotos da raiz (fetch e push): um alvo é estrangeiro só se não for nenhum deles."""
    if "all" not in _OUR:
        out = _git(["-C", ROOT, "config", "--get-regexp", r"^remote\..*\.(url|pushurl)$"]) if ROOT else ""
        _OUR["all"] = {_slug(l.split(" ", 1)[1]) for l in out.split("\n") if " " in l}
    return _OUR["all"]


def network_url(u):
    return bool(re.match(r"^[a-z][a-z0-9+.-]*://|^[^/\s]+@[^/\s]+:|^[A-Za-z0-9.-]+\.[A-Za-z]+:[^/]", u or ""))


def slug_is_foreign(slug):
    """Estrangeiro só se PROVADO: a raiz tem remotos conhecidos e o slug não é nenhum deles."""
    mine = our_slugs()
    return bool(slug) and bool(mine) and not DYNAMIC.search(slug) and "{" not in slug and slug.lower() not in mine


def url_is_ours(url):
    """A URL de destino é o NOSSO projeto? Isenta SÓ URL de rede com slug provadamente estrangeiro.
    Caminho local NUNCA isenta: a 2ª forma o resolvia no disco e errava duas vezes — remoto com `/` no
    nome lido como caminho, e projeto cujo próprio origin é um bare em disco (Elenxo, 3ª passada)."""
    if not url or DYNAMIC.search(url) or not network_url(url):
        return True
    return not slug_is_foreign(_slug(url))


def push_dest_ours(where, remote, cfg):
    """O push vai para o NOSSO projeto? Decide pelo DESTINO (o que `git remote get-url --push` devolve, ou
    a URL literal), nunca pelo `origin` do diretório. Sem prova de estrangeiro, é nosso (fechado)."""
    if where == UNKNOWN or (remote and DYNAMIC.search(remote)) or cfg.get("__dyn__"):
        return True
    base = where or JCWD
    # reescrita de URL (`insteadOf`) ou remoto definido por `-c`: o destino real não se lê aqui
    if any(k.startswith("url.") or (k.startswith("remote.") and k.endswith((".url", ".pushurl"))) for k in cfg):
        return True
    if _git(["-C", base, "config", "--get-regexp", r"^url\..*insteadof$"]):
        return True
    name = remote
    if not name:
        cur = current_branch(base)
        for key in (("branch.%s.pushRemote" % cur) if cur else None, "remote.pushDefault",
                    ("branch.%s.remote" % cur) if cur else None):
            if key:
                v = _git(["-C", base, "config", "--get", key])
                if v:
                    name = v; break
        name = name or "origin"
    # o NOME primeiro, mesmo com `/` (`git remote add a/b <url>` é válido)
    urls = [u for u in _git(["-C", base, "remote", "get-url", "--push", "--all", name]).split("\n") if u.strip()]
    if not urls:
        if not network_url(name):
            return True                                    # nem remoto nem URL de rede: não se prova
        urls = [name]
    return any(url_is_ours(u) for u in urls)


# ── pré-passadas que respeitam aspas ───────────────────────────────────────────────────────────
def find_heredoc_openers(line, state=None):
    """[(delimitador, inerte?)] dos `<<` FORA de aspas (`echo "<<EOF"` não abre nada).
    `state` = [aspa, pilha] em que a linha COMEÇA, e sai como o estado em que ela TERMINA. Sem ele, cada
    linha recomeçava fora de aspas: medido em 2026-10-18 (sinal de um adotante), um `git commit -m "…"` de
    várias linhas fechado na linha do `cat > r.md <<EOF` fazia o `"` de fecho parecer abertura, o `<<EOF`
    parecia estar entre aspas, e o CORPO do heredoc era lido como comando — veto falso no core, aviso
    falso no adotante. O lado perigoso (um `<<EOF` dentro da string tomado por heredoc, engolindo um push)
    já falhava fechado; com o estado carregado ele passa a ser lido como texto, que é o que o bash faz."""
    out, i, n = [], 0, len(line)
    q, stack = (state[0], list(state[1])) if state else (None, [])
    while i < n:
        c = line[i]
        if q == '"' and line.startswith("$(", i):
            stack.append(q); q = None; i += 2; continue   # `$(` reabre o contexto: `"$(cat <<'EOF'` É heredoc
        if q is None and stack and c == ")":
            q = stack.pop(); i += 1; continue
        if q:
            if c == q:
                q = None
            elif c == "\\" and q == '"':
                i += 1
            i += 1; continue
        if c in "'\"":
            q = c; i += 1; continue
        if c == "\\":
            i += 2; continue
        if c == "#" and (i == 0 or line[i - 1] in " \t;&|()"):
            break
        if line.startswith("$((", i):                # `$((1<<x))` é SHIFT, não heredoc: pula a aritmética
            depth, j = 0, i + 1
            while j < n:
                if line[j] == "(":
                    depth += 1
                elif line[j] == ")":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            i = j + 1; continue
        if line.startswith("<<<", i):                # here-string: a palavra vem na própria linha e nada abaixo é corpo
            i += 3; continue
        if line.startswith("<<", i):
            j = i + 2
            if j < n and line[j] == "-":
                j += 1
            while j < n and line[j] in " \t":
                j += 1
            # delimitador = a sequência MÁXIMA de não-metacaracteres (`E@F`, `END:`, `E+F`); a 1ª reescrita
            # parava no 1º símbolo e o resto do comando virava corpo (Elenxo, 2ª passada, B7)
            m = re.match(r"""((?:[^\s|&;()<>'"\\]|\\.|'[^']*'|"[^"]*")+)""", line[j:])
            if m:
                word = m.group(1)
                inert = any(ch in word for ch in "'\"\\")
                out.append((re.sub(r"""['"\\]""", "", word), inert))
                i = j + len(word); continue
        i += 1
    if state is not None:
        state[0], state[1] = q, stack
    return out


SHELL_ON_LINE = re.compile(r"(^|[;&|(]|\s)\s*(\S*/)?(ba|z|da|k)?sh(\s|$)")


def body_substitutions(ln):
    """Substituições de UMA linha de corpo expansível. No corpo as aspas são LITERAIS: `it's $(x)`
    executa `x` — o extrator de linha de comando respeitava o apóstrofo e o perdia (Elenxo, B6)."""
    out, i, n = [], 0, len(ln)
    while i < n:
        if ln[i] == "\\":
            i += 2; continue
        if ln.startswith("$(", i) and not ln.startswith("$((", i):
            j = scan_close(ln, i + 2)
            out.append(ln[i + 2:j - 1]); i = j; continue
        if ln[i] == "`":
            j = ln.find("`", i + 1)
            if j < 0:
                raise Unanalyzable("crase sem fechar no corpo")
            out.append(ln[i + 1:j]); i = j + 1; continue
        i += 1
    return out


NOTE_OPENER = re.compile(r"^\s*(git\s+(commit|tag)|gh\s+(pr|issue|release)\s+(create|edit|comment))\s")
# As formas que `note_owned` sabe ler: variável, aspas e parênteses fechados até o 3º nível. O resto encerra a leitura.
NOTE_VAR = r"\$(?:\w+|\{\w+(?::?[-=+?][^{}()\"'`\\$\n]*)?\}|[?@*#$!-])"
NOTE_GROUP = r"(?!)"
for _ in range(3):
    NOTE_QUOTED = r"""'[^']*'|"(?:[^"\\`$]|\\.|\$%s|%s)*\"""" % (NOTE_GROUP, NOTE_VAR)
    NOTE_GROUP = r"""\((?:(?!\bcase\b)[^()"'`\\#$]|%s|%s|\$?%s)*\)""" % (NOTE_VAR, NOTE_QUOTED, NOTE_GROUP)
NOTE_TOKEN = re.compile(r"""(?P<sep>&&|\|\||;|\||\n|&(?!>))|(?P<open><<(?!<))|(?P<skip>\\\n)|(?P<esc>\\.)|(?P<hash>#)|(?P<word><<<|[<>]&|>\||&>>?"""
                        r"""|[^\s;&|()"'`\\$#]|[^\S\n]|%s|%s|\$?%s)""" % (NOTE_VAR, NOTE_QUOTED, NOTE_GROUP), re.S)
NOTE_CAT = re.compile(r"""(?:"[^"\\`$]*)?\$\(\s*cat\s+<<-?[ \t]*(?:\w+|'\w+'|"\w+"|\\\w+)\s*\Z""")


def note_owned(before, ln):
    """Todo heredoc aberto em `ln` é do próprio comando de nota? A nota só vale para o comando que a recebe.
    `before` são as linhas de comando anteriores. O que não se lê com certeza não é nota."""
    text = before + ln
    seg, i = "", 0
    while i < len(text):
        m = NOTE_TOKEN.match(text, i)
        if not m and text[i] == "(" and not seg.strip():
            seg, i = "", i + 1; continue                   # subshell que segue aberto: o comando de dentro é outro segmento
        if not m:                                          # sobra uma forma: `-m "$(cat <<E` no fim da linha
            return bool(NOTE_CAT.match(text, i) and NOTE_OPENER.match(seg))
        kind, i = m.lastgroup, m.end()
        if kind == "hash" and (not seg or seg[-1] in " \t"):
            i = text.find("\n", i)                         # comentário até o fim da linha
            if i < 0:
                break
        elif kind == "sep":
            seg = ""
        elif kind == "hash" and seg[-1] == ")":
            return False
        elif i > len(before) and (kind == "open" and not NOTE_OPENER.match(seg) or "(" in m.group() and "<<" in m.group()):
            return False
        elif kind != "skip":
            seg += "_" if kind == "esc" else m.group()
    return True


READ = []                        # o texto da linha sem os corpos de heredoc
CITING = re.compile(r"^\s*((echo|printf|grep|egrep|fgrep|rg|git\s+(commit|tag|log|grep)|gh\s+(pr|issue|release)\s+(create|edit|comment|view|list))\s)")
CODE_READER = re.compile(r"\|\s*&?\s*(\S*/)?((ba|z|da|k)?sh|xargs|source|\.|eval|env|sudo|command|while|parallel|ssh)\b|>\(")
PUSH_CALL = re.compile(r"""\bgit["']?(?:\s+-(?:[Cc]\s+)?(?:"[^"]*"|'[^']*'|\$\([^\n;&|)]*\)|\$(?!\()|[^\s"';&|$])+)*\s+["']?push\b""")


def possible_push(text):
    """No texto que a análise não leu, há um `git push` que pode ser invocação? Só não conta o que é citação com certeza."""
    text = text.replace("\\\n", " ")
    calls = [m.start() for m in PUSH_CALL.finditer(text)]
    if not calls or CODE_READER.search(text):
        return bool(calls)
    i, seg = 0, ""
    while calls and i < len(text):
        m = NOTE_TOKEN.match(text, i)
        if not m:
            break
        kind, i = m.lastgroup, m.end()
        cited = kind == "word" and bool(CITING.match(seg)) and not re.search(r"\$\(|^\(", m.group())
        if kind == "hash" and (not seg or seg[-1] in " \t"):
            i, cited = text.find("\n", i), True            # comentário até o fim da linha
            i = len(text) if i < 0 else i
        seg = "" if kind == "sep" else seg + (m.group() if kind != "esc" else "_")
        while calls and calls[0] < i:
            if not cited:
                return True
            calls.pop(0)
    return bool(calls)


def heredocs(text):
    """Corpos de heredoc: inerte → some; expansível → só as substituições; lido por SHELL → código."""
    lines, out, i, pend = text.split("\n"), [], 0, []
    swallowed, loadable, typed, note = [], [], [], False       # `note`: o corpo é mensagem de commit ou texto de PR, que nada carrega
    # função definida na string que RECEBE o heredoc (`run <<EOF`): o corpo pode virar código lá dentro (refutador)
    fnames = set(re.findall(r"(?:^|[;&|({\s])([A-Za-z_][A-Za-z0-9_:.-]*)\s*\(\s*\)", text)) | \
        set(re.findall(r"\bfunction\s+([A-Za-z_][A-Za-z0-9_:.-]*)", text))
    fn_on_line = re.compile(r"(^|[;&|(]|\s)\s*(" + "|".join(re.escape(n) for n in sorted(fnames)) + r")(\s|$)") if fnames else None
    qstate = [None, []]    # aspas abertas entre LINHAS de comando (o corpo de heredoc não conta: é literal)
    while i < len(lines):
        ln = lines[i]
        if pend:
            term, inert, is_code = pend[0]
            if ln.lstrip("\t") == term:
                pend.pop(0)
            elif is_code:
                out.append(ln)                       # `bash <<EOF` executa o corpo
            elif not inert:
                out.extend(body_substitutions(ln))
            swallowed.append(ln)
            if "GIT_" in ln and not note:
                loadable.append(ln.rstrip())
            i += 1
            continue
        out.append(ln)
        note = bool(NOTE_OPENER.match(re.split(r"&&|\|\||;", ln)[-1])) and not re.search(r"[>|]", ln) \
            and "GIT_" in text and note_owned("".join(typed), ln)
        typed.append(ln + "\n")
        opened, full, j = find_heredoc_openers(ln, qstate), ln, i
        while opened and i + 1 < len(lines) and qstate[0]:
            i += 1; j = i                              # aspa aberta: o corpo só começa depois da linha que a fecha
            out.append(lines[i]); typed.append(lines[i] + "\n"); full += "\n" + lines[i]; note = False
            opened += find_heredoc_openers(lines[i], qstate)
        while opened and j + 1 < len(lines) and re.search(r"(?<!\\)(?:\\\\)*\\\Z", lines[j]):
            j += 1                                     # a linha do opener segue na de baixo: ela também é comando
            out.append(lines[j]); typed.append(lines[j] + "\n"); full += "\n" + lines[j]; find_heredoc_openers(lines[j], qstate)
        for term, inert in opened:
            # um SHELL como comando na linha do opener (`bash -s -- x <<E`, `bash /dev/stdin <<E`,
            # `cat <<E | bash`) faz do corpo CÓDIGO; a 1ª regex só aceitava `-letras` (Elenxo, B5)
            # o shell só conta FORA de aspas: `--title "compat com bash 5" --body "$(cat <<'EOF'` não é
            # shell lendo o corpo (falso positivo da 3ª passada do Elenxo, M3)
            bare = re.sub(r"'[^']*'|\"(?:[^\"\\]|\\.)*\"", " ", full)
            bare = re.sub(r"(?m)(^|\s)#.*$", " ", bare)       # nem em comentário (`<<'EOF'  # sobre bash`)
            pend.append((term, inert, bool(SHELL_ON_LINE.search(bare)) or bool(fn_on_line and fn_on_line.search(bare))))
        i += 1
    LOADED.extend(loadable)
    if pend and relevant(swallowed):
        # heredoc sem terminador: o que sumiu como corpo tem a forma do que os vetos guardam — fechado
        OUT.append("__ONION_UNANALYZABLE__ merge=1 main=1 :: heredoc sem terminador engole: " + " ".join(swallowed)[:300])
    READ.append("\n".join(out))
    return READ[-1]


def prepass(text):
    """Continuação de linha, comentário (`#` abrindo palavra), ANSI-C e redirecionamento de fd —
    tudo FORA de aspas simples. O shlex com `commenters="#"` lia `x#; git push -f origin main` como
    comentário e o push sumia da análise (escape NOVO medido pelo Elenxo)."""
    out, i, n, q = [], 0, len(text), None
    while i < n:
        c = text[i]
        if q == "'":
            out.append(c)
            if c == "'":
                q = None
            i += 1; continue
        if c == "\\" and i + 1 == n:
            i += 1; continue                           # barra solta no FIM: o extrator comeu o \n; o bash a ignora
        if c == "\\" and i + 1 < n:
            if text[i + 1] == "\n":
                i += 2; continue                       # continuação de linha: o bash JUNTA (`m\<LF>ain` = `main`)
            out.append(text[i:i + 2]); i += 2; continue
        if q == '"':
            out.append(c)
            if c == '"':
                q = None
            i += 1; continue
        if c == "'":
            q = "'"; out.append(c); i += 1; continue
        if c == '"':
            q = '"'; out.append(c); i += 1; continue
        if text.startswith("$'", i):                  # ANSI-C: decodifica e re-cita
            j, buf = i + 2, []
            while j < n and text[j] != "'":
                if text[j] == "\\" and j + 1 < n:
                    buf.append(text[j:j + 2]); j += 2
                else:
                    buf.append(text[j]); j += 1
            try:
                val = codecs.decode("".join(buf), "unicode_escape")
            except Exception:
                raise Unanalyzable("ANSI-C ilegível")
            out.append(shlex.quote(val)); i = j + 1; continue
        if c == "#" and (i == 0 or text[i - 1] in " \t\n;&|()"):
            j = text.find("\n", i)
            i = n if j < 0 else j
            continue                                    # comentário DE VERDADE
        m = re.match(r"(\d*[<>]&(\d+|-)|&>>?)", text[i:])
        if m and (i == 0 or text[i - 1] in " \t\n;&|()0123456789"):
            out.append(" "); i += len(m.group(0)); continue
        out.append(c); i += 1
    return "".join(out)


def scan_close(text, i):
    """Acha o `)` que fecha um `$(`, respeitando aspas, escape e `$(` aninhado em aspas duplas."""
    depth, n, quote = 1, len(text), None
    while i < n:
        c = text[i]
        if quote == "'":
            if c == "'":
                quote = None
            i += 1; continue
        if c == "\\":
            i += 2; continue
        if quote == '"':
            if c == '"':
                quote = None
            elif text.startswith("$(", i):
                i = scan_close(text, i + 2); continue
            elif c == "`":
                j = text.find("`", i + 1); i = (j + 1) if j >= 0 else n; continue
            i += 1; continue
        if c == "'":
            quote = "'"
        elif c == '"':
            quote = '"'
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise Unanalyzable("$( sem fechar")


def subst_marker(inner):
    if DEFAULT_RE.search(inner):
        return SUBST_DEFAULT
    return SUBST_TOP if TOP_RE.match(inner) else SUBST_CUR if CUR_RE.match(inner) else SUBST


# O que o juiz sabe resolver a MAIS que a atribuição literal (`Q=$R/x`, `B=$(git branch --show-current)`) vale só para o push e o
# fetch: as outras guardas têm a própria leitura disso e seguem vendo o que sempre viram.
SOFT = {}                        # variável → valor
SPLIT_VALS = set()               # palavra que veio de `$X` sem mais nada e cujo valor tem espaço: o bash a parte


def assign(name, value):
    """Atribuição da própria string: a literal vai para ASSIGN; a que só o juiz do push resolve, para SOFT."""
    ASSIGN.pop(name, None); SOFT.pop(name, None)
    if not DYNAMIC.search(value):
        ASSIGN[name] = value
    else:
        v = soften([resolve(value)])[0]
        if not DYNAMIC.search(v):
            SOFT[name] = v
    (TAINTED.add if SUBST_DEFAULT in value else TAINTED.discard)(name)


def soften(words):
    return settle_markers([re.sub(r"\$\{([A-Za-z_]\w*)\}|\$([A-Za-z_]\w*)", lambda m: SOFT.get(m.group(1) or m.group(2), m.group(0)), w)
                           for w in words])


def settle_markers(words):
    """Troca pelo valor real a substituição que o juiz sabe responder. Sem diretório conhecido, ou com a branch mexida na
    própria string, o marcador fica: segue dinâmico."""
    if not any("@TOP@" in w or "@CUR@" in w for w in words):
        return words
    at = places()[0]
    if at == UNKNOWN or len(places()) > 1:
        return words
    top = _git(["-C", at, "rev-parse", "--show-toplevel"])
    cur = "" if SIMCUR.get(repo_key(at)) or repo_key(at) in TOUCHED else current_branch(at)
    out = []
    for w in words:
        if top:
            w = w.replace(SUBST_TOP, top)
        if cur and cur != "__UNKNOWN__":
            w = w.replace(SUBST_CUR, cur)
        out.append(w)
    return out


def extract_substitutions(text):
    inner, out, i, n, quote = [], [], 0, len(text), None
    while i < n:
        c = text[i]
        if quote == "'":
            out.append(c)
            if c == "'":
                quote = None
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            out.append(text[i:i + 2]); i += 2; continue
        if c == "'" and quote is None:
            quote = "'"; out.append(c); i += 1; continue
        if c == '"':
            quote = None if quote == '"' else '"'; out.append(c); i += 1; continue
        if (text.startswith("$(", i) and not text.startswith("$((", i)) or \
                (quote is None and (text.startswith("<(", i) or text.startswith(">(", i))):
            j = scan_close(text, i + 2)
            inner.append(text[i + 2:j - 1]); LOADED.append(text[i + 2:j - 1])
            # o marcador entra SEM espaços: `pulls/$(echo 12)/merge` continua UMA palavra (com espaços o
            # caminho se partia e o merge escapava — Elenxo); `<(…)` vira palavra própria
            if text[i] == "$":
                out.append(subst_marker(text[i + 2:j - 1]))
            else:
                PSUBST_TEXTS.append(text[i + 2:j - 1]); out.append(" " + PSUBST + " ")
            i = j; continue
        if c == "`":
            j = text.find("`", i + 1)
            if j < 0:
                raise Unanalyzable("crase sem fechar")
            inner.append(text[i + 1:j]); LOADED.append(text[i + 1:j]); out.append(subst_marker(text[i + 1:j]))
            i = j + 1; continue
        out.append(c); i += 1
    return "".join(out), inner


# ── palavras ───────────────────────────────────────────────────────────────────────────────────
def resolve(word):
    def sub(m):
        name = m.group(1) or m.group(2)
        return ASSIGN.get(name, m.group(0))
    return re.sub(r"\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)", sub, word)


def drop_redirects(words):
    out, k = [], 0
    while k < len(words):
        w = words[k]
        if w in ("<<<",) and k + 1 < len(words):
            out.append("<<<"); out.append(words[k + 1]); k += 2; continue
        if w.startswith("<<"):
            k += 1 if w != "<<" and w != "<<-" else 2; continue
        m = REDIR.match(w)
        if m:
            k += 1 if m.group(3) else 2
            continue
        out.append(w); k += 1
    return out


def strip_prefix(words, env):
    """Tira palavras-chave, atribuições e invólucros; `env` recebe as atribuições de prefixo."""
    while words:
        w = words[0]
        if w in KEYWORDS:
            words = words[1:]; continue
        # `re.S`: o valor citado pode ter QUEBRA DE LINHA (`A=$'b\nc' git push origin main`, `A="b<LF>c" gh pr merge 1`).
        # Sem ele, `(.*)$` não casava, a atribuição virava o NOME do comando e o push passava com rc 0 (SAC-390, 2026-11-11)
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$", w, re.S)
        if m:
            env[m.group(1)] = m.group(2); words = words[1:]; continue
        if w.startswith("\\") and len(w) > 1:
            words = [w[1:]] + words[1:]; continue
        base = os.path.basename(w)
        if base in SIMPLE_WRAPPERS:
            words = words[1:]
            while words and words[0].startswith("-"):
                words = words[1:]
            continue
        if base == "env" and len(words) > 1:
            rest = words[1:]
            while rest and (rest[0].startswith("-") or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", rest[0])):
                opt = rest[0]; rest = rest[1:]
                if opt in ("-S", "--split-string") and rest:
                    return ["__ONION_RESPLIT__", rest[0]] + rest[1:]
                if opt.startswith("--split-string="):
                    return ["__ONION_RESPLIT__", opt.split("=", 1)[1]] + rest
                if opt.startswith("-S") and len(opt) > 2:
                    return ["__ONION_RESPLIT__", opt[2:]] + rest
                # `env -C D`/`--chdir=D` MUDA o diretório do comando: era consumido como opção e o comando era julgado no
                # diretório de fora (`env --chdir=.claude/skills/x mkdir hooks` passava, SAC-390). O `command` o segue como `cd`
                if opt in ("-C", "--chdir") and rest:
                    env.setdefault(CHDIR_KEY, []).append(rest[0])
                elif opt.startswith("--chdir="):
                    env.setdefault(CHDIR_KEY, []).append(opt.split("=", 1)[1])
                elif opt.startswith("-C") and len(opt) > 2:
                    env.setdefault(CHDIR_KEY, []).append(opt[2:])
                if opt in WRAPPER_ARG_OPTS["env"] and rest:
                    rest = rest[1:]
                elif "=" in opt and not opt.startswith("-"):
                    k, v = opt.split("=", 1); env[k] = v
            words = rest; continue
        if base in WRAPPER_ARG_OPTS:
            argopts = WRAPPER_ARG_OPTS[base]; words = words[1:]
            while words and words[0].startswith("-"):
                opt = words[0]; words = words[1:]
                if DYNAMIC.search(opt):
                    raise Unanalyzable("opção de invólucro só conhecida em runtime")
                if opt in argopts and "=" not in opt and words:
                    if DYNAMIC.search(words[0]):
                        raise Unanalyzable("argumento de invólucro só conhecido em runtime")
                    words = words[1:]
            if base == "timeout" and words:
                if DYNAMIC.search(words[0]):
                    raise Unanalyzable("duração do timeout só conhecida em runtime")
                words = words[1:]
            continue
        return words
    return words


def chdir_target(c, b):
    """O diretório de `env -C c` partindo de `b`, com a regra do `cd` literal: dinâmico, relativo a um desconhecido ou
    ausente no disco é DESCONHECIDO. O juiz que o lib hospeda pode redefini-la (o do adotante lê `$HOME`)."""
    if DYNAMIC.search(c):
        return UNKNOWN
    c = os.path.expanduser(c)
    if b == UNKNOWN and not os.path.isabs(c):
        return UNKNOWN
    p = os.path.normpath(c if os.path.isabs(c) else os.path.join(b, c))
    return p if os.path.isdir(p) else UNKNOWN


def other_project(path):
    return not same_project(path)


def gh_explicit_slugs(words, env):
    """Repositórios que a linha do gh NOMEIA: `-R`/`--repo`, `GH_REPO`, URL do GitHub posicional
    (`gh pr merge https://github.com/o/r/pull/5` escolhe o repo pela URL — Elenxo, 3ª passada),
    `repos/<o>/<r>` na API e o repo posicional de `gh repo <sub>`. `owner/repo` solto NÃO conta fora de
    `gh repo`: `gh pr merge fix/x` é BRANCH, e lê-la como slug estrangeiro isentaria um merge nosso."""
    out, k = [], 1
    while k < len(words):
        w = words[k]
        if w in ("-R", "--repo") and k + 1 < len(words):
            out.append(words[k + 1]); k += 2; continue
        if w.startswith("--repo="):
            out.append(w.split("=", 1)[1])
        m = re.match(r"^(?:https?://)?(?:www\.)?github\.com[/:]([^/\s]+/[^/\s#?]+)", w) or \
            re.match(r"^git@github\.com:([^/\s]+/[^/\s]+)", w)
        if m:
            out.append(m.group(1))
        m = re.match(r"^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#\d+$", w)   # `gh pr merge owner/repo#5`
        if m:
            out.append(m.group(1))
        m = re.search(r"(?:^|/)repos/([^/]+/[^/?\s]+)", w)
        if m and "api" in words:
            out.append(m.group(1))
        k += 1
    rest = [w for w in words[1:] if not w.startswith("-")]
    if rest[:1] == ["repo"] and len(rest) >= 3 and re.match(r"^[^/\s]+/[^/\s]+$", rest[2]):
        out.append(rest[2])
    v = env.get("GH_REPO", ASSIGN.get("GH_REPO"))
    if v:
        out.append(v)
    return [re.sub(r"\.git$", "", x).lower() for x in out]


def gh_other_project(words, env):
    """O `gh` mira OUTRO projeto? Só com PROVA: todo repo nomeado é estrangeiro; sem repo nomeado, o
    diretório é outro projeto CONHECIDO e não é chamada de API (a API sem `repos/<slug>` não diz o repo:
    `/repositories/<id>/…` escapava). `gh repo set-default` na string e `GH_HOST` cancelam a isenção."""
    if GH_SETDEFAULT[0] or "GH_HOST" in env or "GH_HOST" in ASSIGN:
        return False
    d = CWD[-1] or JCWD
    if d == UNKNOWN or not other_project(d):
        # do NOSSO diretório nada se isenta, nem com slug "estrangeiro": o GitHub REDIRECIONA nome antigo
        # de repo renomeado (`onion-claude` ≡ `onion-evolve` nesta casa), e o hook não vê o alias
        return False
    slugs = gh_explicit_slugs(words, env)
    if slugs:
        return all(slug_is_foreign(x) for x in slugs)
    return "api" not in words


# ── ONDE O GIT PODE RODAR (SAC-1210, 2ª passada) ────────────────────────────────────────────────────────────────────
# `worktree add …; cd …; git push` roda na pasta ATUAL quando o `cd` falha. O juiz do push guarda as pastas possíveis: onde
# está enquanto a cadeia de `&&` segue (o `cd` deu certo) e onde pode estar quando ela se rompe (`;`, quebra de linha,
# `||`, pipe, condição). Julga-se o push em CADA uma. A CWD continua como era para as outras guardas.
PLACE = [None, None]             # [pastas enquanto a cadeia segue, pastas se ela se romper]; None = a da CWD


class FnBrace(str):
    """A `{` que abre o corpo de uma função: ele se julga na definição, mas o `cd` dele só vale na chamada."""


def places():
    return PLACE[0] or [CWD[-1] or JCWD]


def either(*lists):
    """As pastas das listas, sem repetir, na ordem; além de 8 não se enumera."""
    out = list(dict.fromkeys(x for l in lists for x in l))
    return out if len(out) <= 8 else [UNKNOWN]


def move_place(lit):
    """O `cd` para `lit` (None = não se segue). Só é certo o que vai para pasta que já existe."""
    before, after, sure = places(), [], True
    for b in before:
        p = os.path.normpath(os.path.join(b, lit)) if lit and (b != UNKNOWN or os.path.isabs(lit)) else UNKNOWN
        if p == UNKNOWN or not os.path.isdir(p):
            sure, p = False, p if new_worktree(p) else UNKNOWN
        after.append(p)
    after = either(after)                                  # a nova vem primeiro
    PLACE[:] = [after, after if sure else either(after, PLACE[1] or before)]


class Chain:
    """A cadeia de comandos de um texto: diz se o `cd` que passou vale, e até quando o sucesso dele segue provado. Só `&&` e a
    condição do `if`/`while` provam; `exit`, `return` e `set -e` não (3ª passada: nem sempre encerram o script)."""
    def __init__(self):
        self.op, self.frames = ";", []
        self.pre = self.base = self.now = self.torn = places()

    def both(self, dirs):
        PLACE[:] = [list(dirs), list(dirs)]

    def start(self, seg):
        self.now, self.torn = places(), PLACE[1] or places()
        for w in seg:
            if w in ("if", "while", "until", "for", "case", "{", "function"):
                # quadro: [palavra, pastas se o bloco não rodar, pastas no fim de cada ramo, pastas na entrada]
                self.frames.append(["function" if isinstance(w, FnBrace) else w, [] if w == "{" and self.op not in ("&&", "||") else self.torn, [], self.torn])
                if w == "{":
                    self.both(places())
                if w == "function":
                    break
            elif w in ("then", "do") and self.frames:
                self.frames[-1][1] = either(self.frames[-1][1], places())
                # o corpo só roda se a condição deu certo: o separador antes de `then` vale por `&&`
                self.both(self.pre if self.frames[-1][0] in ("if", "while") else places())
            elif w in ("else", "elif") and self.frames:
                self.frames[-1][2] += places(); self.both(self.frames[-1][1])
                if w == "else":
                    self.frames[-1][1] = []
            elif w in ("}", "fi", "done", "esac") and self.frames:
                kind, skipped, ends, entry = self.frames.pop()
                end = either(places(), ends)
                PLACE[:] = [end if kind == "{" else either(end, skipped), either(end, skipped)]
                if kind == "function":
                    self.both(entry)
                self.now = self.torn = entry
                continue
            elif w != "!":
                break
            self.now, self.torn = places(), PLACE[1] or places()

    def end(self, seg, after):
        """`after` é o operador que vem depois. Um comando que mudou de pasta (o `cd`, ou a função que o traz) só vale se rodou."""
        if places() != self.now:
            if self.op.startswith("|") or after in ("|", "|&", "&"):
                self.both(either(places(), PLACE[1] or [], self.now, self.torn))   # `a || cd x` pode não rodar; no pipe e no fundo não vale fora
            elif self.op == "&&":
                PLACE[1] = either(PLACE[1] or places(), self.torn)
        if "!" in seg[:2]:
            PLACE[0] = PLACE[1]                            # `! cd x && …` segue quando o `cd` FALHOU

    def sep(self, op):
        self.pre = places()
        if op != "&&":
            PLACE[0] = PLACE[1]
        if op == "&":
            self.both(either(places(), self.base))         # a lista inteira foi para o fundo: o `cd` dela não vale aqui
        if op in (";", "&"):
            self.base = places()
        self.op = op


# ── QUAL REPOSITÓRIO O GIT USA (2026-12-27) ──────────────────────────────────────────────────────────────────────────
# O juiz recusa o push e o fetch de destino que só se conhece na hora (`$B`, `$(…)`) quando a linha troca o repositório ou a
# config do git: a branch sai de uma pasta e o push de outra. Por extenso, segue o juízo de sempre.
# Contam as variáveis do `git help git` que levam o git a outro repositório, outras refs ou outra config. Ficam de fora:
# GIT_CEILING_DIRECTORIES e GIT_DISCOVERY_ACROSS_FILESYSTEM (só dizem até onde procurar para cima), GIT_CONFIG_NOSYSTEM e
# GIT_CONFIG_GLOBAL|SYSTEM=/dev/null (só tiram config), GIT_INDEX_FILE e GIT_OBJECT_DIRECTORY (não mudam branch nem remoto).
# A atribuição simples conta mesmo sem `set -a` à vista: a variável pode já estar exportada. O `-C` não entra: o destino por
# `$(…)` sai da pasta da sessão, e é ela que o juiz lê.
# TETO: lê o texto da linha, não o que ela carrega ao rodar. É camada de conformidade, não fronteira de segurança.
REPO_VAR = r"GIT_(?:DIR|WORK_TREE|COMMON_DIR|NAMESPACE|CONFIG_(?:GLOBAL|SYSTEM|COUNT|PARAMETERS|KEY_\d+|VALUE_\d+))"
REPO_SET = re.compile(r"(?<![\w$])(" + REPO_VAR + r")(?:\[[^\]]*\])?(\+?)=(.*)", re.S)
REPO_BARE = re.compile(r"^(?:\w+=)?(" + REPO_VAR + r")$")
REPO_NAMED = re.compile(r"(?<![\w$])(" + REPO_VAR + r")(?!\w)")
REPO_OPTS = {"--git-dir": "GIT_DIR", "--work-tree": "GIT_WORK_TREE", "--namespace": "GIT_NAMESPACE"}
REPO_ENV = {}                    # variável → valor literal; None = foi mexida e o valor não se prova
REPO_SCOPE = []                  # o mesmo, só enquanto dura o comando que a recebe (`GIT_DIR=x bash -c '…'`)
READERS = {"read", "mapfile", "readarray", "getopts", "for", "select"}


REPO_CITED = re.compile(r"(?<![\w$])(" + REPO_VAR + r")(?:\[[^\]]*\])?:?\+?=(?!/dev/null)")
REPO_DEFAULT = re.compile(r"\$\{(" + REPO_VAR + r"):?=")     # `${GIT_DIR:=x}` também atribui
REPO_PREFIXED = re.compile(r"(?:^|[;&|(\n]|\benv\s)[ \t]*(?:\w+=[^\s;&|]*[ \t]+)*" + REPO_VAR + r"=[^\s;&|]*[ \t]+\w")   # vale só para o comando que a recebe
VALUES = []                      # valor que a linha guarda em variável ou posicional e que cita a atribuição
LOADED = []                      # texto que a linha pode carregar: o das substituições e o dos corpos de heredoc


def name_forms(w):
    """A palavra com as chaves do NOME expandidas (`{GIT_DIR,X}=v`); o valor nunca se expande."""
    head, eq, val = w.partition("=")
    if "{" not in head or not re.match(r"^[\w{},.$\[\]+]+$", head):
        return [w]
    forms = brace_expand(head)
    return ["GIT_DIR=$_"] if SUBST in forms[0] else [f + eq + val for f in forms]


def from_line(w):
    """A palavra dinâmica pode trazer texto desta linha? Substituição e posicional, sim; variável, só se a linha também a nomeia."""
    names = re.findall(r"\$\{?[!#]?(\w+|[@*])", w)
    return SUBST in w or PSUBST in w or "`" in w or any(not n[0].isalpha() and n[0] != "_" or re.search(r"(?<![\w${])" + n + r"(?!\w)", raw) for n in names)


def loaded_names(args):
    """As variáveis de repositório que o texto carregado por `args` pode atribuir: mexidas, de valor que não se prova."""
    args = [a for a in args if a.startswith(("<<", "/dev/", "/proc/")) or from_line(a)]
    texts = [t for t in LOADED if "GIT_" in t and not REPO_PREFIXED.search(t)] if args else []
    if any("$" in a for a in args):
        texts += VALUES + [v for v in SOFT.values() if "GIT_" in v]
    return {n: None for t in texts for n in REPO_CITED.findall(t)}


def file_of_line(a):
    """O arquivo do `source` também é citado em outro ponto da linha, que pode tê-lo escrito."""
    plain = lambda t: re.sub(r"\$\{(\w+)\}", r"$\1", re.sub(r"[\"']", "", t))
    return len(a) > 1 and not a.startswith(("/dev/", "<<")) and plain(raw).count(plain(a)) > 1


def note_repo_env(seg, cond):
    """Anota em REPO_ENV o que o comando deixa valendo na linha; devolve o que só vale para ele."""
    words = [resolve(w) for w in seg]
    if not REPO_ENV and not LOADED and not any("GIT" in w or "{" in w or w in DECLARERS for w in words):
        return {}
    words = [e for w in words for e in name_forms(w)]
    REPO_ENV.update((n, None) for w in words if "${GIT_" in w for n in REPO_DEFAULT.findall(w))
    k = 0
    while k < len(words) and (words[k] in KEYWORDS or words[k].startswith("-") or re.match(r"^[A-Za-z_]\w*(\[[^\]]*\])?\+?=", words[k])
                              or os.path.basename(words[k].lstrip("\\")) in SIMPLE_WRAPPERS | {"env"} | set(WRAPPER_ARG_OPTS)):
        k += 1
    head = os.path.basename(words[k].lstrip("\\")) if k < len(words) else ""
    found, sure = {}, not cond and seg[0] not in KEYWORDS
    if head in ("", "set") or head in DECLARERS or words[k:k + 2] == ["printf", "-v"]:
        VALUES.extend(w for w in words if "GIT_" in w and (head in ("set", "printf") or not REPO_SET.match(w)))
    for w in words[:k] if head in TEXT_SINKS or head in ("git", "gh") else words:
        m = REPO_SET.search(w) if head == "eval" else REPO_SET.match(w)
        if m and not (m.group(1) in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM") and m.group(3) in ("", "/dev/null")) \
                and (m.group(3) or m.group(2) or m.group(1) != "GIT_DIR"):      # com `GIT_DIR=` vazio o git não acha repositório
            found[m.group(1)] = m.group(3) if sure and head != "eval" and not m.group(2) and not re.search(r"[{}]", m.group(3)) \
                and not DYNAMIC.search(m.group(3)) else None
    if head in DECLARERS or head in READERS or words[k:k + 2] == ["printf", "-v"]:
        for w in words[k + 1:]:
            m = REPO_BARE.match(w)
            if m:
                found.setdefault(m.group(1), REPO_ENV.get(m.group(1)) if head in DECLARERS else None)
            elif head in DECLARERS and DYNAMIC.search(w.split("=", 1)[0]):
                found.update(loaded_names([w]))
        REPO_ENV.update(found)
        return {}
    if head == "eval":
        found.update(loaded_names(words[k + 1:]))
    if head in ("source", "."):
        REPO_ENV.update(loaded_names(words[k + 1:]))
        REPO_ENV.update((n, None) for w in words[k + 1:] for n in REPO_CITED.findall(w))
        if any(file_of_line(w) for w in words[k + 1:] + list(seg)[1:]):
            REPO_ENV.update((n, None) for n in REPO_CITED.findall(raw))
        return {}
    if head in ("", "eval"):
        REPO_ENV.update(found)
        return {}
    if head == "unset":
        REPO_ENV.update((w, None) for w in words[k + 1:] if w in REPO_ENV)
    if any(os.path.basename(w) == "env" for w in words[:k]) and DYNAMIC.search(head):
        found.update(loaded_names([head]))                 # `env $(…) git …`: a substituição pode trazer a atribuição
    if any(os.path.basename(w) == "env" for w in words[:k]) and any(re.match(r"^-(u|i|$)|^--(unset|ignore)", w) for w in words[:k]):
        found = {**{n: None for n in REPO_ENV}, **found}
    return found


def repo_switch(words, env):
    """O que troca o repositório ou a config deste git: nome → valor literal, ou None quando o valor não se prova."""
    out = dict(REPO_ENV)
    for d in REPO_SCOPE:
        out.update(d)
    seen = env.get("GIT_DIR", ASSIGN.get("GIT_DIR"))
    if (seen or "GIT_DIR" in out) and out.get("GIT_DIR") != seen:
        out["GIT_DIR"] = None                              # o `git_target` leria outro valor
    i, end = 1, git_globals(words)[0]
    while i < end:
        name, eq, val = words[i].partition("=")
        if name in REPO_OPTS:
            val = val if eq else words[i + 1] if i + 1 < len(words) else ""
            out[name] = None if DYNAMIC.search(val) else val
            if name == "--git-dir":
                out.pop("GIT_DIR", None)                   # a opção vence a variável
        elif words[i] == "--bare":
            out["--bare"] = ""
        i += 2 if not eq and (name in REPO_OPTS or name in ("-C", "-c", "--config-env", "--attr-source", "--super-prefix")) else 1
    return out


def git_target(words, env):
    """Repositório que o git vai operar. `--git-dir`/`GIT_DIR` DECIDEM (relativos ao `-C`/cwd); `-C` e o
    `cd` dão o cwd; `--work-tree` NÃO muda o repositório (a 1ª versão o tratava como alvo e isentava
    `git --work-tree=../other push -f origin main`, que empurra o NOSSO repo — Elenxo)."""
    cwd, gitdir, i = CWD[-1] or JCWD, None, 1
    while i < len(words):
        w = words[i]
        if w == "-C" and i + 1 < len(words):
            p = words[i + 1]
            cwd = p if os.path.isabs(p) else (UNKNOWN if cwd == UNKNOWN else os.path.join(cwd, p))
            i += 2; continue
        if w == "-c" and i + 1 < len(words):
            i += 2; continue
        m = re.match(r"^--git-dir=(.+)$", w)
        if m:
            gitdir = m.group(1); i += 1; continue
        if w == "--git-dir" and i + 1 < len(words):        # a forma com espaço (refutador isolado do SAC-666, F6)
            gitdir = words[i + 1]; i += 2; continue
        if re.match(r"^--work-tree=", w):
            i += 1; continue
        if w == "--work-tree" and i + 1 < len(words):
            i += 2; continue
        # as outras opções globais (`--no-pager`, `--attr-source <árvore>` …) não mudam o lugar e não param a leitura
        if w in ("--namespace", "--exec-path", "--config-env", "--attr-source", "--super-prefix") and i + 1 < len(words):
            i += 2; continue
        if w.startswith("-"):
            i += 1; continue
        break
    v = env.get("GIT_DIR", ASSIGN.get("GIT_DIR"))
    if v and gitdir is None:
        if DYNAMIC.search(v):
            return None
        gitdir = v
    if gitdir:
        if cwd == UNKNOWN and not os.path.isabs(gitdir):
            return UNKNOWN
        g = gitdir if os.path.isabs(gitdir) else os.path.join(cwd, gitdir)
        return re.sub(r"/\.git/?$", "", g)
    return cwd


BRACE_MAX = 256                  # além disto não se enumera: a palavra volta marcada como só conhecida na hora


def brace_expand(word):
    out, todo = [], [word]
    while todo:
        w = todo.pop()
        m = re.search(r"\{([^{}]*)\}", w)
        if not m or ("," not in m.group(1) and ".." not in m.group(1)):
            out.append(w); continue
        parts = m.group(1).split(",") if "," in m.group(1) else [m.group(1)]
        size = len(out) + len(todo) + len(parts)
        if size > BRACE_MAX or size * len(w) > 4000000:
            return [word + SUBST]
        todo.extend(w[:m.start()] + p + w[m.end():] for p in reversed(parts))
    return out


# Opção longa ABREVIADA do `git push` (fix/vetos-fail-closed, passada adversarial, 2026-10-11): o git aceita
# qualquer prefixo único (`--mi`/`--mirr` = `--mirror`, `--al` = `--all`, `--b` = `--branches`). Medido num
# remoto bare: `git push --mirr origin` fez "main -> main (forced update)" e passava pelos dois vetos com rc 0.
# Prefixo ambíguo (`--forc`, `--fo`) o próprio git recusa, e aqui fica como está.
PUSH_LONG = ("all", "atomic", "branches", "delete", "dry-run", "exec", "follow-tags", "force", "force-if-includes",
             "force-with-lease", "ipv4", "ipv6", "mirror", "no-verify", "porcelain", "progress", "prune", "push-option",
             "quiet", "receive-pack", "recurse-submodules", "repo", "set-upstream", "signed", "tags", "thin", "verbose",
             "verify")


def push_long_opt(a):
    if not a.startswith("--") or len(a) < 3:
        return a
    name, eq, val = a[2:].partition("=")
    if name in PUSH_LONG or (name.startswith("no-") and name[3:] in PUSH_LONG):
        return a
    cands = [o for o in PUSH_LONG if o.startswith(name)]
    return "--" + cands[0] + eq + val if len(cands) == 1 else a


PUSH_CFG = re.compile(r"^(remote\.[^=]*\.(push|mirror|pushurl|url)|push\.default|branch\.[^=]*\.(merge|remote|pushremote)|"
                      r"url\.[^=]*\.(pushinsteadof|insteadof))(=|$)", re.I)


# ── O DESTINO EFETIVO PELA CONFIG DO GIT (SAC-1210, 2026-12-16) ─────────────────────────────────────────────────────
# Medido no git 2.43 com remoto bare: com `remote.origin.push=refs/heads/feat:refs/heads/main` (ou `push.default=upstream` e
# `branch.feat.merge=refs/heads/main`) não só `git push`, mas também `git push origin feat` escreve na MAIN: o refspec só
# com a origem passa pelo mapa da config. `git push origin HEAD` e `feat:feat` não passam. E o remoto do push nu é o
# `branch.<b>.pushRemote`, o `remote.pushDefault`, o `branch.<b>.remote` ou o único remoto, não sempre o `origin`.
# O juiz lê a config REAL do repo onde o comando roda, com o `-c` e o `git config` literal da própria string por cima, e
# julga o destino. Nada vai à rede: `git push --dry-run` conecta no remoto e roda o pre-push.
STR_CFG = {}                     # chave → valores gravados por `git config` na própria string (contam JUNTO com a config real)
SIMCUR = {}                      # repositório → branch que um checkout/switch da própria string deixou
TOUCHED = set()                  # repositórios cuja branch ou upstream a própria string mudou
ALIAS_SEEN = set()
STR_ALIAS = {}                   # `git config alias.x …` da própria string: chave → valores
INJ_CFG = re.compile(r"(^|[\s'\"])(remote|push|branch|url|include|includeif)\.", re.I)
GIT_KNOWN = frozenset(("add am apply archive bisect blame branch bundle cat-file check-ignore checkout cherry cherry-pick clean "
                       "clone commit commit-tree config count-objects describe diff diff-tree fetch for-each-ref format-patch "
                       "fsck gc grep hash-object help init log ls-files ls-remote ls-tree merge merge-base merge-tree mv notes "
                       "pull push range-diff read-tree rebase reflog remote reset restore rev-list rev-parse revert rm "
                       "send-pack shortlog show show-ref stash status submodule subtree switch symbolic-ref tag update-index "
                       "update-ref var version worktree write-tree").split())
_CFG_ALL = {}


_CFG_FAIL = {}                   # base → causa da leitura que FALHOU (≠ config vazia)
_CFG_FILES = {}                  # base → arquivos de onde a config veio (o repo, o global, os incluídos)


def repo_cfg(base):
    """Toda a config do repo numa leitura só: chave em minúsculas → lista de valores, na ordem do git. Três estados: leu,
    vazia e FALHOU (`_CFG_FAIL`): quem julga push ou fetch recusa a que falhou, nunca a trata como vazia."""
    if base not in _CFG_ALL:
        d, files = {}, set()
        if base != UNKNOWN:
            rc, out, err = run_git(["-C", base, "config", "--list", "-z", "--show-origin", "--includes"])
            if rc != 0:
                _CFG_FAIL[base] = err or "rc %s" % rc
            parts = out.split("\0")
            for origin, item in zip(parts[0::2], parts[1::2]):
                if origin.startswith("file:"):
                    files.add(os.path.realpath(os.path.join(base, origin[5:])))
                k, sep, v = item.partition("\n")
                if k:
                    d.setdefault(k.strip().lower(), []).append(v if sep else "true")
        _CFG_ALL[base], _CFG_FILES[base] = d, files
    return _CFG_ALL[base]


# O que a PRÓPRIA string grava na config antes do push: o disco ainda mostra a config velha, e o juiz não a prova.
CFG_WRITES = []                  # (repositório ou None = vale para todos, opaca?, descrição)
FILE_TOUCH = []                  # (diretório, palavra, comando) de quem pode escrever em arquivo
CFG_PATH = re.compile(r"(\.git/([^\s'\"]*/)?(config|config\.worktree|remotes/[^\s'\"]+|branches/[^\s'\"]+)|\.gitconfig|/git/config)(?![\w.-])")
FILE_READERS = TEXT_SINKS - {"tee", "sed"} | {"git", "gh", "ls", "stat", "file", "cmp", "find", "realpath", "readlink", "md5sum", "sha256sum",
                                              "more", "cd", "[[", "bat", "du"}
DIR_WRITERS = {"cp", "mv", "install", "rsync", "ln", "tar", "unzip"}


def common_dir(where):
    return os.path.realpath(_git(["-C", where or JCWD, "rev-parse", "--path-format=absolute", "--git-common-dir"]) or where or JCWD)


def note_file_touch(raw_words):
    """Guarda o que um comando pode ter ESCRITO: alvo de redirecionamento, e as palavras de quem não é só leitor."""
    at, k = CWD[-1] or JCWD, 0
    while k < len(raw_words):
        m = REDIR.match(raw_words[k])
        if m and m.group(2) != "<":
            t = m.group(3) or (raw_words[k + 1] if k + 1 < len(raw_words) else "")
            if t and t != "/dev/null":
                FILE_TOUCH.append((at, t, ">"))
            k += 1 if m.group(3) else 2; continue
        k += 1
    rw = [w for w in raw_words if w not in KEYWORDS and not re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w)]
    base = os.path.basename(rw[0]) if rw else ""
    if rw and (base not in FILE_READERS or base == "sed" and any(w.startswith(("-i", "--in-place")) for w in rw)):
        FILE_TOUCH.extend((at, w, base) for w in rw[1:] if not w.startswith("-") and len(w) < 4096)


def config_written(where, opaque_only=False):
    """-> o que, nesta string, gravou a config do repositório `where` antes deste comando; "" quando nada."""
    if CFG_WRITES:
        here = None if where == UNKNOWN else common_dir(where)
        for key, opaque, desc in CFG_WRITES:
            if (opaque or not opaque_only) and (key is None or here is None or key == here):
                return desc
    if FILE_TOUCH:
        files = _CFG_FILES.get(where or JCWD, set())
        dirs = {os.path.dirname(f) for f in files}
        for at, w, base in FILE_TOUCH:
            if CFG_PATH.search(w):
                return "%s em %s" % (base, w[:80])
            if DYNAMIC.search(w) or at == UNKNOWN and not os.path.isabs(w):
                continue
            p = os.path.realpath(os.path.join(at, os.path.expanduser(w)))
            if p in files or (base in DIR_WRITERS and p in dirs):
                return "%s em %s" % (base, w[:80])
    return ""


def legacy_remote(name, where):
    """O remoto mora em `.git/remotes/<r>` ou `.git/branches/<r>` (formato antigo, com `Push:` e `Pull:` próprios)?"""
    if not name or DYNAMIC.search(name) or where == UNKNOWN or name.startswith(("/", ".", "~")) or ":" in name:
        return False
    return any(os.path.isfile(os.path.join(common_dir(where), d, name)) for d in ("remotes", "branches"))


class PushCfg:
    """A config que vale para UM comando: `.all` soma o arquivo, o `-c` e o `git config` da string; `.one` é o último valor
    do arquivo ou do `-c`, mais os da string (que podem ter falhado: contam os dois lados)."""
    def __init__(self, where, inline):
        self.inline, self.wide = inline, where == UNKNOWN
        # pasta só conhecida em runtime: ou é a casa, e vale a config dela, ou é outro repo, que daqui não se lê (limite)
        bases = list({common_dir(b): b for b in (ROOT, JCWD) if b}.values()) if self.wide else [where or JCWD]
        self.file = repo_cfg(bases[0])
        for b in bases[1:]:
            self.file = {k: self.file.get(k, []) + repo_cfg(b).get(k, []) for k in {**self.file, **repo_cfg(b)}}
        self.fail = next((_CFG_FAIL[b] for b in bases if b in _CFG_FAIL), "")

    def all(self, key):
        key = key.lower()
        return self.file.get(key, []) + [v for k, v in self.inline if k == key] + STR_CFG.get(key, [])

    def one(self, key):
        key = key.lower()
        v = self.file.get(key, []) + [v for k, v in self.inline if k == key]
        v = v if self.wide else v[-1:]
        return v + STR_CFG.get(key, [])

    def remotes(self):
        ks = list(self.file) + [k for k, _ in self.inline] + list(STR_CFG)
        return sorted({m.group(1) for m in (re.match(r"^remote\.(.+)\.(url|fetch|push|pushurl)$", k) for k in ks) if m})

    def groups(self, names):
        """Os nomes mais os membros do grupo (`remotes.<grupo>`), quando o nome é de um."""
        return [m for n in names for m in [n] + [x for v in self.all("remotes.%s" % n) for x in v.split()]]

    def default_remote(self, cur, push=True):
        keys = (["branch.%s.pushremote" % cur] if cur and push else []) + (["remote.pushdefault"] if push else []) + \
               (["branch.%s.remote" % cur] if cur else [])
        for key in keys:
            if self.one(key):
                return self.one(key)
        rs = self.remotes()
        return rs if len(rs) == 1 else ["origin"]

    def upstream_mode(self):
        return any(v.lower() in ("upstream", "tracking") for v in self.one("push.default"))


def cfg_true(vals):
    return any((v or "").lower() in ("true", "1", "yes", "on") for v in vals)


def short_head(ref):
    return re.sub(r"^(refs/)?heads/", "", ref.lstrip("+"))


def repo_key(where):
    return where if where == UNKNOWN else os.path.realpath(where or JCWD)


def branches_now(where):
    """As branches em que o repo PODE estar quando o comando roda: a do disco e a que a própria string deixou."""
    out = [current_branch(where)]
    sim = SIMCUR.get(repo_key(where))
    return out + ([sim] if sim and sim not in out else [])


def own_checkout(path):
    """`path` está no MESMO repositório em disco que a raiz (worktrees inclusive)? Clone descartável não conta: a ref que
    as travas leem é a deste repo, e refazer origin/main num clone do mktemp é a rotina dos refutadores (corpus, 16/12)."""
    a, b = (_git(["-C", d, "rev-parse", "--path-format=absolute", "--git-common-dir"]) if d else "" for d in (path, ROOT))
    return bool(a) and bool(b) and os.path.realpath(a) == os.path.realpath(b)


def is_protected(name, where):
    name = short_head(name).lower()
    return name in {p.lower() for p in protected_branches(where)}


def mapped_dsts(src, remotes, pc, where):
    """Destinos que a CONFIG dá a um refspec só com a origem (`git push origin feat`); [] quando ela não o muda."""
    name, out = short_head(src), []
    if DYNAMIC.search(src):
        return out                                         # refspec que não se lê já é recusado por quem chama
    for r in remotes:
        for spec in pc.all("remote.%s.push" % r):
            left, sep, right = spec.lstrip("+").partition(":")
            if not sep or not left:
                continue
            left, right = short_head(left), short_head(right)
            if "*" in left:
                pre, _, suf = left.partition("*")
                if name.startswith(pre) and name.endswith(suf):
                    out.append(right.replace("*", name[len(pre):len(name) - len(suf)]))
            elif left == name:
                out.append(right)
    if pc.upstream_mode():
        out += [short_head(v) for v in pc.one("branch.%s.merge" % name)]
        if repo_key(where) in TOUCHED:
            out.append("main")                             # `switch -c x origin/main` grava o upstream no mesmo comando
    return out


def push_dsts_without_spec(where, pc, tags_only=False):
    """Destino de um push SEM refspec e sem `remote.<r>.push`: decide o `push.default`.
    `tags_only` (`git push [<remoto>] --tags`, 2026-11-06): o git empurra SÓ refs/tags, e a branch atual não vai
    junto — medido com git 2.43.0 em remoto bare, nos modos simple, current e upstream. A 1ª redação herdava a
    branch atual e, sentada na main, vetava o push de tags (e no adotante, onde o aviso virou veto, travava).
    O `matching` não foi medido e segue fechado; o espelho também."""
    if any(v.lower() == "matching" for v in pc.one("push.default")):
        return ["main"]
    if tags_only:
        return []
    out = []
    for cur in branches_now(where):
        if cur == "__UNKNOWN__":
            out.append("main"); continue                   # nem a branch nem a config se leem: fechado, com o porquê
        if pc.upstream_mode() and cur:
            if repo_key(where) in TOUCHED:
                out.append("main")
            out += [short_head(v) for v in pc.one("branch.%s.merge" % cur)] or [cur]
        else:
            out.append(cur or "__HEAD__")
    return out


def env_injects_cfg(env):
    """O ambiente da própria linha (ou atribuído na string) troca a config de remoto, push, branch ou url?"""
    vals = dict(ASSIGN); vals.update(env or {})
    for k, v in vals.items():
        if (k == "GIT_CONFIG_PARAMETERS" or k.startswith("GIT_CONFIG_KEY_")) and (DYNAMIC.search(v) or INJ_CFG.search(v)):
            return True
        if k in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM") and v not in ("/dev/null", ""):
            return True
        if k in ("HOME", "XDG_CONFIG_HOME", "GIT_COMMON_DIR") and v != os.environ.get(k):
            return True                                    # outro HOME é outra config global
    return False


def config_write(rest):
    """`git config …` que GRAVA → (chave, valor); None em leitura, remoção e edição."""
    pos, k = [], 1
    while k < len(rest):
        a = rest[k]
        if a in ("-f", "--file", "--blob", "--type", "--default", "--comment", "--value", "--url"):
            k += 2; continue
        if a.startswith("--get") or a.startswith("--unset") or a in ("-l", "--list", "-e", "--edit", "--remove-section", "--rename-section"):
            return None
        if not a.startswith("-") or pos:
            pos.append(a)
        k += 1
    if pos[:1] == ["set"]:
        pos = pos[1:]
    elif pos[:1] and pos[0] in ("get", "list", "unset", "edit", "remove-section", "rename-section"):
        return None
    return (pos[0].lower(), pos[1]) if len(pos) >= 2 else None


def config_write_refusal(key, val, pc, where):
    """-> por que gravar `key=val` leva um push à produção ou um fetch a reescrever origin/<produção>; "" quando não leva."""
    dyn = bool(DYNAMIC.search(val))
    m = re.match(r"^remote\.(.+)\.(push|mirror|fetch)$", key)
    if m and m.group(2) == "mirror":
        return "todo push a esse remoto vira espelho e reescreve a produção" if dyn or cfg_true([val]) else ""
    if m and m.group(2) == "push":
        left, sep, right = val.lstrip("+").partition(":")
        dst = short_head(right if sep else left)
        if dyn or not dst or any(fnmatch.fnmatchcase(p.lower(), dst.lower()) for p in protected_branches(where)):
            return "o push a esse remoto passa a escrever no ramo de produção (%s)" % val
        return ""
    if m:
        return "o fetch desse remoto passa a reescrever refs/remotes/origin/<produção> de outra fonte (%s)" % val \
            if spec_forges(val, m.group(1), where) else ""
    def tracks():
        return any(is_protected(v, where) and not is_protected(b.group(1), where)
                   for d in (pc.file, STR_CFG) for k, vs in d.items() for b in [re.match(r"^branch\.(.+)\.merge$", k)] if b for v in vs)
    if key == "push.default":
        if dyn or val.lower() == "matching":
            return "o push sem refspec passa a levar todas as branches de mesmo nome, a de produção inclusive"
        if val.lower() in ("upstream", "tracking") and tracks():
            return "há branch de trabalho que acompanha a produção, e com push.default=%s o push dela escreve lá" % val
    m = re.match(r"^branch\.(.+)\.merge$", key)
    if m and pc.upstream_mode() and (dyn or is_protected(val, where)) and not is_protected(m.group(1), where):
        return "com push.default=upstream, o push de %s passa a escrever no ramo de produção" % m.group(1)
    return ""


# ── O FETCH QUE FORJA origin/<produção> (SAC-1210) ──────────────────────────────────────────────────────────────────
# `refs/remotes/origin/main` é de onde o registro de membros e as catracas leem. O fetch só a escreve honestamente quando
# traz a MESMA branch do remoto origin, com a URL do arquivo de config. Medidas as formas que a forjavam: outro remoto (por
# `-c` ou gravado) com refspec para ela, URL ou caminho com `+main:refs/remotes/origin/main`, `--refmap`, `fetch --all` e
# `remote update` sobre um remoto assim, e `-c url.<x>.insteadOf`.
ORIGIN_NS = "refs/remotes/origin/"


def spec_forges(spec, remote, where):
    """O refspec pode escrever em `origin/<produção>` sem ser a cópia fiel dela? Prova-se o SEGURO: destino por extenso que não
    é a produção nem ponteiro para ela, ou `refs/heads/X` para `origin/X` do próprio origin. A origem curta (`main`) não serve: do lado de lá uma tag de mesmo nome vence a branch. E
    `origin/HEAD` é ponteiro: escrever nele escreve na produção."""
    s = spec.strip().lstrip("+")
    left, sep, right = s.partition(":")
    if s.startswith("^") or (sep and not right):
        return False
    if not sep:
        return bool(DYNAMIC.search(s))
    right = re.sub(r"/{2,}", "/", right)
    cut = re.search(r"[$`*?\[]|" + SUBST, right)
    pre = right[:cut.start()] if cut else right
    if not pre.startswith("refs/"):
        if cut and DYNAMIC.search(right) and any(x.startswith(pre) for x in ("refs/", "remotes/")):
            return True                                    # destino só conhecido em runtime
        root = "refs/" if re.match(r"^(heads|tags|remotes)/", pre) else "refs/heads/"
        pre, right = root + pre, root + right
    if not cut:
        # destino por extenso: só importa a produção. A ref pode ser um ponteiro (`symbolic-ref`) para ela
        right = (_git(["-C", where or JCWD, "symbolic-ref", "-q", right]) if where != UNKNOWN else "") or right
        name = right[len(ORIGIN_NS):]
        if not right.startswith(ORIGIN_NS) or not (name.upper() == "HEAD" or is_protected(name, where)):
            return False
        pre = right
    elif not (pre.startswith(ORIGIN_NS) or ORIGIN_NS.startswith(pre)):
        return False
    if remote != "origin":
        return True
    name = right[len(ORIGIN_NS):]
    if not DYNAMIC.search(s) and left == "refs/heads/" + name and name != "HEAD" and pre.startswith(ORIGIN_NS):
        return False
    # `refs/pull/*/head` para `origin/pr/*`: a pasta literal prova que nem a produção nem o HEAD estão no alcance
    folder = pre[len(ORIGIN_NS):].rpartition("/")[0]
    return not folder or any(p.startswith(folder + "/") for p in protected_branches(where))


FETCH_VALUED = ("depth deepen shallow-since shallow-exclude refmap upload-pack jobs negotiation-tip server-option filter "
                "recurse-submodules-default submodule-prefix strategy strategy-option cleanup").split()
FETCH_LONG = FETCH_VALUED + (
    "all append atomic dry-run force keep multiple auto-maintenance auto-gc prune prune-tags quiet verbose tags ipv4 ipv6 unshallow "
    "update-shallow refetch progress set-upstream show-forced-updates write-fetch-head write-commit-graph porcelain prefetch "
    "negotiate-only stdin update-head-ok recurse-submodules rebase ff ff-only commit edit squash autostash stat summary log signoff "
    "verify verify-signatures allow-unrelated-histories gpg-sign").split()


def fetch_long_opt(a):
    """-> (nome sem `--`, valor ou None, exata?). Abreviação única se resolve; a ambígua ou desconhecida volta como veio."""
    name, eq, val = a[2:].partition("=")
    val = val if eq else None
    if name in FETCH_LONG or (name.startswith("no-") and name[3:] in FETCH_LONG):
        return name, val, True
    cands = [o for o in FETCH_LONG if o.startswith(name)]
    return (cands[0] if len(cands) == 1 else name), val, False


def alias_value(name, inline, where):
    """O alias do git com este nome: o do `-c` vence o gravado nesta string, que vence o do arquivo."""
    key = "alias." + name.lower()
    for vals in ([v for k, v in inline if k == key], STR_ALIAS.get(key), repo_cfg(where or JCWD).get(key)):
        if vals:
            return vals[-1].strip()
    return ""


def git_globals(words):
    """-> (índice do subcomando, config de `-c` [(chave, valor)], a fonte da config não se lê?)."""
    i, inline, opaque = 1, [], False
    while i < len(words):
        w = words[i]
        if w == "-c" and i + 1 < len(words):
            k, sep, v = words[i + 1].partition("=")
            inline.append((k.lower(), v if sep else "true"))
            opaque = opaque or bool(DYNAMIC.search(k)) or bool(re.match(r"^include(if)?\.", k, re.I))
            i += 2; continue
        if w == "--config-env" or w.startswith("--config-env="):
            opaque = True
        if w in ("-C", "--git-dir", "--work-tree", "--namespace", "--config-env", "--attr-source", "--super-prefix"):
            i += 2; continue
        if not w.startswith("-"):
            break
        i += 1
    return i, inline, opaque


NET_VERBS = ("push", "fetch", "pull", "remote", "send-pack")


def settle_verb(words):
    """O verbo e os argumentos de rede como o bash os entrega: valor literal com espaço se parte (`V="push origin x"; git $V`),
    e verbo só conhecido em runtime se julga como push, que é o pior que ele pode ser."""
    # `V="push origin $(…)"; git $V`: a variável sem aspas se parte em palavras, como o bash faz
    soft = [p for w, v in zip(words, soften(words)) for p in ((v.split() or [v]) if v != w and re.match(r"^\$(\w+|\{\w+\})$", w) else [v])]
    i = git_globals(soft)[0]
    if i >= len(soft):
        return words
    if soft[i].lower() in GIT_KNOWN and soft[i] not in NET_VERBS:
        return words                                       # verbo que não é de rede: as outras guardas veem o de sempre
    words = soft
    def split(w):
        return (w.split() or [w]) if w in SPLIT_VALS else [w]
    head = split(words[i])
    rest = head[1:] + list(words[i + 1:])
    if DYNAMIC.search(head[0]) and any(not w.startswith("-") for w in rest):
        head[0] = "push"                                   # sem argumento literal não há o que julgar
    if head[0] in NET_VERBS:
        rest = [p for w in rest for p in split(w)]
    return list(words[:i]) + [head[0]] + rest


def expand_git_alias(words, where):
    """O comando com o alias do git trocado pelo texto dele (por `-c`, gravado na string ou no arquivo). O de shell (`!cmd`)
    fica como está: quem chama o analisa como texto."""
    for _ in range(8):
        i, inline, _o = git_globals(words)
        if i >= len(words) or words[i].lower() in GIT_KNOWN:
            break
        val = alias_value(words[i], inline, where)
        if not val or val.startswith("!"):
            break
        try:
            exp = shlex.split(val)
        except ValueError:
            exp = val.split()
        words = list(words[:i]) + exp + list(words[i + 1:])
    return words


def fetch_forgery(words, where, env):
    """-> por que este fetch/pull/remote update pode reescrever refs/remotes/origin/ de outra fonte; "" quando se PROVA que não."""
    if where and DYNAMIC.search(where):
        where = UNKNOWN
    words = expand_git_alias(words, where)
    i, inline, opaque = git_globals(words)
    rest = words[i:]
    if rest[:1] == ["remote"]:
        sub = [a for a in rest[1:] if a not in ("-v", "--verbose")]
        if sub[:1] == ["add"] and any(a.startswith("--mirror") for a in sub) and any(re.match(r"^(--fetch|-[a-z]*f[a-z]*)$", a) for a in sub):
            return "remote add em espelho com fetch copia toda ref do outro remoto"
        if sub[:1] != ["update"]:
            return ""
        rest, every = ["fetch"], True
    elif rest[:1] in (["fetch"], ["pull"]):
        every = False
    else:
        return ""
    pos, refmap, odd, multiple, inj, j = [], None, "", False, opaque or env_injects_cfg(env), 1
    while j < len(rest):
        a = rest[j]
        if a == "--":
            pos += rest[j + 1:]; break
        if a.startswith("--"):
            name, val, exact = fetch_long_opt(a)
            if not exact:
                odd = a
            if name in FETCH_VALUED and val is None:
                j += 1
                val = rest[j] if j < len(rest) else ""
            if name == "all":
                every = True
            elif name == "multiple":
                multiple = True
            elif name == "stdin":
                return "o refspec vem da entrada padrão e não se lê aqui"
            elif name == "refmap":
                refmap = (refmap or []) + [val]
            elif name == "upload-pack":
                inj = True
        elif a.startswith("-") and len(a) > 1:
            for n, ch in enumerate(a[1:], 2):
                if ch in "josX":                           # leva valor: o resto da palavra, ou a palavra seguinte
                    j += 1 if n == len(a) else 0
                    break
                if ch in "Sr":                             # valor opcional, só colado
                    break
                if ch not in "aftpPnkuqvm46e":
                    odd = a
        else:
            pos += brace_expand(a)
        j += 1
    pc = PushCfg(where, inline)
    if pc.fail:
        return "a config do repo não pôde ser lida (%s), e sem ela o destino do fetch não se prova" % pc.fail
    wrote = config_written(where, opaque_only=True)
    if wrote:
        return "a própria linha grava config antes do fetch (%s), e o destino não se prova" % wrote
    if odd and (pos[1:] or refmap is not None or pos[:1] not in ([], ["origin"])):
        return "a opção %s está abreviada ou não é conhecida; escreva-a por extenso" % odd
    inj = inj or any(re.match(r"^(url\.|remote\.origin\.(url|vcs|uploadpack|proxy))", k) for k, _ in inline)
    explicit = []
    if every or odd:
        remotes = sorted(set(pc.remotes()) | set(pos[:1]))
    elif multiple:
        remotes = pos
    else:
        remotes = pos[:1] or pc.default_remote(current_branch(where), push=False)
        explicit = pos[1:]
    for r in pc.groups(remotes):
        if DYNAMIC.search(r) or re.search(r"[*?\[]", r):
            return "o remoto %s só se conhece em runtime" % r
        if where == UNKNOWN and r != "origin" and not pc.all("remote.%s.fetch" % r) and not explicit:
            return "a pasta só se conhece em runtime, e o que o remoto %s escreve sai da config dela" % r
        if not pc.all("remote.%s.url" % r) and legacy_remote(r, where):
            return "o remoto %s mora num arquivo de formato antigo (.git/remotes ou .git/branches), que não se lê aqui" % r
        for spec in explicit + (refmap if refmap is not None else pc.all("remote.%s.fetch" % r)):
            # com a fonte trocada no próprio comando (URL, include, upload-pack), nem o refspec honesto do origin vale
            if DYNAMIC.search(spec):
                return "o refspec %s só se conhece em runtime; escreva-o por extenso" % spec
            if spec_forges(spec, "" if inj else r, where):
                return "o refspec %s, do remoto %s%s, pode escrever em origin/<produção>" % (spec, r, " com a fonte trocada no próprio comando" if inj else "")
    return ""


def dst_of(s, force):
    """Destino canônico de UM refspec (sem o `+`)."""
    if re.search(r"\$\{[^}]*[:=?+-][^}]*\}", s):
        # `${B:-main}`: o `:` é da expansão, não do refspec (Elenxo, B4); o valor-padrão literal conta
        if re.search(r"\$\{[^}]*[:]?[-=]\s*(refs/heads/)?main\s*\}", s):
            return "main"
        s = re.sub(r"\$\{[^}]*\}", "$V", s)
    dst = s.split(":", 1)[1] if ":" in s else s
    return dst




def only_remote_cfg(cfg, env):
    """A config dinâmica não pode mudar o DESTINO: só há `GIT_CONFIG_*` que não toca remoto, push, branch nem url."""
    return set(cfg) <= {"__dyn__"} and not STR_CFG and not env_injects_cfg(env) \
        and any(k.startswith("GIT_CONFIG") for k in list(env or {}) + list(ASSIGN))


def config_reads(rest):
    """`git config …` que só LÊ."""
    args = rest[1:]
    if any(a.startswith("--get") or a in ("-l", "--list") for a in args):
        return True
    if any(a in ("-e", "--edit", "--add", "--unset", "--unset-all", "--replace-all", "--remove-section", "--rename-section") for a in args):
        return False
    pos, k = [], 0
    while k < len(args):
        if args[k] in ("-f", "--file", "--blob", "--type", "--default", "--comment", "--value", "--url"):
            k += 2; continue
        if not args[k].startswith("-") or pos:
            pos.append(args[k])
        k += 1
    if pos[:1] and pos[0] in ("get", "list"):
        return True
    return len(pos) < 2 and pos[:1] not in (["set"], ["unset"], ["edit"], ["remove-section"], ["rename-section"])


def note_config_write(rest, where):
    """Guarda o `git config` da string para o push seguinte e acusa a gravação que leva à produção."""
    if config_reads(rest):
        return
    kv = config_write(rest)
    key, val = kv or ("", "")
    elsewhere = any(a in ("--global", "--system", "-f", "--file") or a.startswith("--file=") or re.match(r"^-f.", a) for a in rest[1:])
    opaque = not kv or elsewhere or bool(DYNAMIC.search(key)) or bool(re.match(r"^include(if)?\.", key))
    CFG_WRITES.append((None if elsewhere or where == UNKNOWN else common_dir(where), opaque, "git " + " ".join(rest)[:120]))
    if not kv:
        return
    if key.startswith("alias."):
        STR_ALIAS.setdefault(key, []).append(val); return
    if DYNAMIC.search(key) or \
            not (PUSH_CFG.match(key) or re.match(r"^remote\..+\.(mirror|fetch)$|^remote\.pushdefault$", key)):
        return
    why = config_write_refusal(key, val, PushCfg(where, []), where) if same_project(where) else ""
    STR_CFG.setdefault(key, []).append(val)
    if why:
        OUT.append("__ONION_CFGWRITE__ git config %s %s: %s" % (key, " ".join(val.split()), " ".join(why.split())))


def note_worktree_add(rest, where):
    """`git worktree add <dir> …`: o `cd <dir>` seguinte entra nela, com a config deste repositório."""
    pos, new, k = [], "", 2
    while k < len(rest):
        a = rest[k]
        if a in ("-b", "-B", "--reason", "--orphan") and k + 1 < len(rest):
            new = rest[k + 1] if a != "--reason" else new
            k += 2; continue
        if not a.startswith("-"):
            pos.append(a)
        k += 1
    if not pos or DYNAMIC.search(" ".join(pos + [new])) or where == UNKNOWN or "--detach" in rest:
        return
    path = os.path.normpath(os.path.join(where or JCWD, os.path.expanduser(pos[0])))
    if not os.path.isdir(path):
        branch = new or (short_head(pos[1]) if len(pos) > 1 else os.path.basename(path))
        WT_NEW[path] = (where or JCWD, branch)


def note_branch_change(rest, where):
    """Guarda a branch que `checkout`/`switch` da string deixa: o push sem refspec seguinte parte dela."""
    if rest[0] not in ("checkout", "switch", "branch"):
        return
    key, args = repo_key(where), rest[1:]
    if rest[0] == "branch":
        if any(a in ("-u", "-t", "-m", "-M") or a.startswith(("--set-upstream", "--track", "--move")) for a in args):
            TOUCHED.add(key)
        return
    if "--" in args:
        return
    new = next((args[k + 1] for k, a in enumerate(args[:-1]) if a in ("-b", "-B", "-c", "-C", "--create", "--force-create", "--orphan")), None)
    pos = [a for a in args if not a.startswith("-")]
    if new or "-" in args or any(a in ("-t", "--track") or a.startswith("--track=") for a in args):
        TOUCHED.add(key)                                   # branch nova pode nascer acompanhando a produção; a existente se lê
    if new or len(pos) == 1 or "-" in args:
        SIMCUR[key] = new or (pos[0] if pos and "-" not in args else None)


LAST_SPECS = [[]]                # os refspecs do último push analisado, como a linha os escreve


def canonical_git(words, where, env=None, shaky=False, torn=""):
    """-> (linha canônica, remoto, é-push?); a config de `-c` fica em LAST_CFG para a isenção. `shaky`: a pasta saiu de um
    `cd` que não se prova (a produção pode ser a de outro repo); `torn`: a causa, quando há mais de uma pasta possível."""
    i, cfg, dyn_cfg, inline = 1, {}, False, []
    _n, all_inline, opaque_cfg = git_globals(words)
    if where and where != UNKNOWN and not new_worktree(where) and not os.path.isdir(where):
        where = UNKNOWN                                    # `-C "$d"`, ou pasta que a linha ainda vai criar
    unknown = where == UNKNOWN
    LAST_CFG[0] = cfg
    while i < len(words):
        w = words[i]
        if w == "-c" and i + 1 < len(words):
            kv = words[i + 1]
            if PUSH_CFG.match(kv) or re.match(r"^remote\.pushdefault(=|$)", kv, re.I):
                if DYNAMIC.search(kv):
                    dyn_cfg = True
                k, _, v = kv.partition("=")
                cfg[k.lower()] = v if _ else "true"
                inline.append((k.lower(), v if _ else "true"))
            i += 2; continue
        if w == "-C" and i + 1 < len(words):
            i += 2; continue
        # a forma com espaço das globais com valor (`--git-dir .git push -f`): sem isto o valor vira o verbo
        if w in ("--git-dir", "--work-tree", "--namespace", "--config-env", "--attr-source", "--super-prefix") and i + 1 < len(words):
            if w == "--config-env":
                dyn_cfg = True
            i += 2; continue
        if re.match(r"^--(git-dir|work-tree|namespace|exec-path|config-env|attr-source)=", w) or \
           w in ("--no-pager", "--bare", "-P", "-p", "--paginate", "--no-replace-objects", "--literal-pathspecs"):
            if w.startswith("--config-env="):
                dyn_cfg = True
            i += 1; continue
        break
    rest = words[i:]
    if not rest:
        return None, None, False
    if rest[0].lower() not in GIT_KNOWN and re.match(r"^[A-Za-z][A-Za-z0-9-]*$", rest[0]):
        # alias por `-c` (`git -c alias.c=clean c -fdx` é `git clean -fdx`; a seção e o nome não têm caixa, o valor se parte
        # como o git o parte, e alias de alias se expande) e alias GRAVADO na config (SAC-1210): o que já está no arquivo
        # rodava como verbo desconhecido. O de shell (`!cmd`) se analisa como texto; o teto corta o alias que se chama
        val = alias_value(rest[0], all_inline, where)
        if not val and (opaque_cfg or config_written(where, opaque_only=True)):
            OUT.append("__ONION_UNANALYZABLE__ merge=0 main=1 :: verbo do git que pode vir de config que não se lê aqui [push]: " + " ".join(words)[:300])
        if val.startswith("!"):
            text = val[1:] + " " + " ".join(shlex.quote(w) for w in rest[1:])
            if text not in ALIAS_SEEN and (relevant([text]) or re.search(r"\bgit\b", text)):
                ALIAS_SEEN.add(text)
                CWD.append(where or CWD[-1])               # o alias de shell roda no repositório do `-C`
                place, PLACE[:] = PLACE[:], [None, None]
                try:
                    scoped(text, 2)
                finally:
                    CWD.pop(); PLACE[:] = place
                    ALIAS_SEEN.discard(text)               # só barra a recursão: a outra pasta possível também se julga
        elif val and rest[0].lower() not in ALIAS_SEEN:
            ALIAS_SEEN.add(rest[0].lower())
            try:
                exp = shlex.split(val)
            except ValueError:
                exp = val.split()
            try:
                return canonical_git(words[:i] + exp + rest[1:], where, env, shaky, torn)
            finally:
                ALIAS_SEEN.discard(rest[0].lower())
    if (env and any(k.startswith("GIT_CONFIG") for k in env)) or env_injects_cfg(env):
        dyn_cfg = True
    if dyn_cfg:
        cfg["__dyn__"] = "1"
    if rest[0] == "config":
        note_config_write(rest, where)
        return "git " + " ".join(rest), None, False
    if rest[0] == "subtree" and rest[1:2] == ["push"]:
        pos, k = [], 2
        while k < len(rest):
            a = rest[k]
            if a in ("-P", "--prefix", "-m", "--message") and k + 1 < len(rest):
                k += 2; continue
            if not a.startswith("-"):
                pos.append(a)
            k += 1
        rest = ["push"] + pos[:2]
    if rest[0] == "remote":
        sub = [a for a in rest[1:] if a not in ("-v", "--verbose")]
        if sub[:1] and sub[0] in ("add", "rename", "remove", "rm", "set-url", "set-branches"):
            CFG_WRITES.append((None if where == UNKNOWN else common_dir(where), sub[0] in ("set-url", "rename") or sub[0] == "add" and any(a.startswith("--mirror") for a in sub),
                               "git " + " ".join(rest)[:120]))
    if rest[:2] == ["worktree", "add"]:
        note_worktree_add(rest, where)
    note_branch_change(rest, where)
    send_pack = rest[0] == "send-pack"
    if rest[0] != "push" and not send_pack:
        return "git " + " ".join(rest), None, False
    # `force` = força DURA (`-f`, `--force`, `+ref`, `--mirror`); `lease` = só `--force-with-lease`/`--force-if-includes`,
    # que o git recusa se o remoto andou. A linha canônica as distingue (`--force` x `--force-with-lease`): o
    # protect-main veta a dura em qualquer branch e a com lease só na produção (fix/deny-field-notes-1124).
    force, lease, flags, pos, j, repo_opt, odd = False, False, [], [], 1, "", ""
    while j < len(rest):
        a = push_long_opt(rest[j])
        if a == "--":
            pos += rest[j + 1:]; break
        if a.startswith("--"):
            if a.startswith(("--force-with-lease", "--force-if-includes")):
                lease = True
            elif a.startswith("--force") or a == "--mirror":
                force = True
            if a in ("--mirror", "--all", "--branches"):
                pos.append("__ALL__")
            if a.startswith("--repo="):
                repo_opt = a[7:]
            elif a == "--repo" and j + 1 < len(rest):
                repo_opt = rest[j + 1]
            if a in ("--repo", "--receive-pack", "--exec", "--push-option", "--recurse-submodules") and j + 1 < len(rest):
                j += 1
            name = a[2:].partition("=")[0]
            if not send_pack and name not in PUSH_LONG and not (name.startswith("no-") and name[3:] in PUSH_LONG):
                odd = a
            if not a.startswith("--force"):
                flags.append(a)
        elif a.startswith("-") and len(a) > 1:
            if "f" in a[1:]:
                force = True
            rf = a.replace("f", "")
            if rf not in ("-", ""):
                flags.append(rf)
            if a.endswith("o") and a.count("o") == 1 and j + 1 < len(rest):
                j += 1                                     # `-o x`, `-uo x`
            if not send_pack and re.sub(r"o.*$", "", a[1:]).strip("vqnfdu46"):
                odd = a
        else:
            pos.append(a)
        j += 1
    pos = [e for s in pos for e in brace_expand(s)]       # `{main,feat}`, `{origin,feat}`: o bash EXPANDE
    remote, specs = (pos[0], pos[1:]) if pos and pos[0] != "__ALL__" else ("", pos)
    LAST_SPECS[0] = specs
    remote = remote or repo_opt                            # `--repo=x` vale quando não há remoto posicional
    dsts, why = [], []
    pc = PushCfg(where, inline)
    rnames = pc.groups([remote] if remote else pc.default_remote(current_branch(where)))
    # O que o juiz não resolve por inteiro não se prova seguro: recusa, com a causa e a saída (SAC-1210, refutador)
    wrote = config_written(where)
    same = wrote and "a própria linha grava config antes do push (%s); faça o push em outro comando" % wrote
    doubts = [
        pc.fail and "a config do repo não pôde ser lida (%s), e é ela que diz o destino" % pc.fail,
        opaque_cfg and "a linha traz config de outra fonte (include, chave dinâmica ou --config-env), que não se lê aqui",
        same,
        any(DYNAMIC.search(r) or re.search(r"[*?\[]", r) for r in rnames) and "o remoto %s só se conhece em runtime; escreva o nome dele" % "/".join(rnames),
        # `$C:refs/heads/x`: o destino já está por extenso, e a causa é a origem dinâmica (3ª passada)
        any(DYNAMIC.search(x) for x in specs) and ("a origem do refspec %s só se conhece em runtime; escreva-a por extenso" if all(
            ":" in x and not DYNAMIC.search(x.split(":", 1)[1]) for x in specs if DYNAMIC.search(x)) else
            "o refspec %s só se conhece em runtime; escreva a branch por extenso") % " ".join(x for x in specs if DYNAMIC.search(x)),
        odd and "a opção %s não é conhecida; escreva-a por extenso" % odd,
        any(not pc.all("remote.%s.url" % r) and legacy_remote(r, where) for r in rnames) and "o remoto mora num arquivo de formato antigo, que não se lê aqui",
    ]
    for d in doubts:
        if d:
            dsts.append("main"); why.append(d)
    if any(cfg_true(pc.one("remote.%s.mirror" % r)) for r in rnames):
        force = True; dsts.append("main")                  # remoto-espelho: todo push é `--mirror` (força)
    if not specs:
        # sem refspec o git consulta a CONFIG. O `remote.<r>.push` LITERAL é lido e julgado como refspec
        pushcfg = [x for r in rnames for x in pc.all("remote.%s.push" % r) if x.strip()]
        if dyn_cfg or any(DYNAMIC.search(x) for x in pushcfg):
            dsts.append("main")                            # refspec de config que não se lê aqui
            why.append("a config do push muda no próprio comando e o destino não se prova")
        elif pushcfg:
            specs = pushcfg
            why.append("remote.%s.push manda para %s" % ("/".join(rnames), " ".join(pushcfg)))
        else:
            dsts += push_dsts_without_spec(where, pc, tags_only="--tags" in flags)
            why.append("sem refspec, o destino sai da branch atual e do push.default")
    else:
        # com refspec só de ORIGEM a config ainda mapeia o destino (medido); `x:y`, `+x`, HEAD e `@` não passam por ela
        srcs = [x for x in specs if x != "__ALL__" and ":" not in x and not x.startswith(("+", "refs/tags/")) and x not in ("HEAD", "@")]
        if srcs and dyn_cfg \
                and not only_remote_cfg(cfg, env):
            dsts.append("main")
            why.append("a config do push muda no próprio comando e o destino não se prova")
        for x in srcs:
            m = mapped_dsts(x, rnames, pc, where)
            if m:
                dsts += m
                why.append("a config (remote.*.push ou push.default=upstream) manda %s para %s" % (x, " ".join(m)))
    branch = None
    for s in specs:
        if s == "__ALL__" or s == ":":
            dsts.append("main"); continue
        if s.startswith("+"):
            force = True; s = s[1:]
        dst = dst_of(s, force)
        if dst in ("", "HEAD", "@") or (":" not in s and s in ("HEAD", "@")):
            branch = branch or current_branch(where)
            dst = "__DYNAMIC__" if branch == "__UNKNOWN__" else (branch or "__HEAD__")
            if is_protected(SIMCUR.get(repo_key(where)) or "", where):
                dsts.append("main")                        # `git switch main && git push origin HEAD`
        dst = re.sub(r"/{2,}", "/", dst)
        dst = re.sub(r"^(refs/heads/|heads/)", "", dst)
        dst = re.sub(r"[~^][0-9]*$|#.*$", "", dst)          # `main^0`, `main~0`, `main#x`
        if dst.lower() == "main":
            dst = "main"
        elif re.search(r"[*?\[]", dst):
            dst = "main"                                   # glob cobre a main (`refs/heads/*`)
        elif DYNAMIC.search(dst):
            if SUBST_DEFAULT in dst or any(re.search(r"\$\{?" + v + r"\b", dst) for v in TAINTED):
                dst = "main"                               # a substituição calcula a branch PADRÃO
            else:
                dst = "__DYNAMIC__"                        # só conhecido em runtime
        dsts.append(dst)
    # destino só conhecido em runtime não se prova: recusa. O laço sobre lista LITERAL (`for br in fix/a; do git push origin
    # "$br"`, o 2º falso positivo de produção, 2026-09-01) chega aqui já desenrolado, com o nome no lugar (`unroll_for`),
    # e `$(git branch --show-current)` chega resolvido (`settle_markers`).
    if "__DYNAMIC__" in dsts:
        dsts = ["main" if d == "__DYNAMIC__" else d for d in dsts]
        why.append("o destino só se conhece em runtime; escreva o nome da branch")
    # o ramo de PRODUÇÃO resolvido (`master` num gitflow clássico) vira o token `main` que os hooks julgam;
    # vale também para o destino que veio da config/branch atual (push nu), que não passou pelo laço acima
    prot = {p.lower() for p in protected_branches(where) | (protected_branches(UNKNOWN) if unknown or shaky else frozenset())
            | (protected_branches(ROOT) if unknown and ROOT else frozenset())}   # caixa: o mesmo critério do `main` acima
    dsts = ["main" if d.lower() in prot else d for d in dsts]
    if unknown and "main" in dsts and (not specs or any(x.lstrip("+") in ("HEAD", "@") for x in specs)):
        why.insert(0, "a pasta onde o git roda só se conhece em runtime (ou ainda não existe), e com ela a branch atual")
    if torn and "main" in dsts:
        why.insert(0, torn)
    if why and "main" in dsts:
        OUT.append("__ONION_PUSHWHY__ " + " ".join("; ".join(why).split()))
    if "--dry-run" in flags or "-n" in flags:
        return "git push --dry-run (inerte)", remote, True
    # A dúvida da config gravada na mesma linha entra como UM `main` a mais. Se é o único, o destino nomeado
    # não é a produção, e a recusa diz a causa real em vez de «alvo MAIN» (SAC-1210, 2026-12-16)
    if same and dsts.count("main") == 1:
        OUT.append("__ONION_PUSHSAMELINE__ " + " ".join(wrote.split()))
    return "git push" + (" --force" if force else " --force-with-lease" if lease else "") + "".join(" " + f for f in flags) + \
           (" " + remote if remote else "") + "".join(" " + d for d in dsts), remote, True


def canonical_gh(words):
    rest, i = [], 1
    while i < len(words):
        w = words[i]
        if w in ("-R", "--repo") and i + 1 < len(words):
            i += 2; continue
        if w.startswith("--repo="):
            i += 1; continue
        rest.append(w); i += 1
    if rest[:1] == ["api"]:
        # o gh usa pflag: `-XPUT`, `-X=PUT`, `-fk=v`, `-Fk=v`, `--input=f` são a MESMA opção colada.
        # A 1ª reescrita só via a forma separada e emitia `--method GET -XPUT …` (Elenxo, 2ª passada, B3).
        # O ENDPOINT é o 1º posicional; as regras do gate olham SÓ para ele. A 2ª forma emitia todos os
        # argumentos juntos e `-f body='… /merges …'` (texto de um comentário) casava a rota (Elenxo, 3ª, M5).
        method, fields, k, vals, ep = None, False, 1, [], None
        ARG_OPTS = ("-H", "--header", "-q", "--jq", "-t", "--template", "--cache", "-p", "--preview", "--hostname")
        while k < len(rest):
            a = rest[k]
            if a in ("-X", "--method") and k + 1 < len(rest):
                method = rest[k + 1].upper(); k += 2; continue
            m = re.match(r"^(?:-X=?|--method=)(.+)$", a)
            if m:
                method = m.group(1).upper(); k += 1; continue
            if a in ("-f", "-F", "--field", "--raw-field") and k + 1 < len(rest):
                fields = True; vals.append(rest[k + 1]); k += 2; continue
            m = re.match(r"^(?:-[fF]=?|--field=|--raw-field=)(.+)$", a)
            if m:
                fields = True; vals.append(m.group(1)); k += 1; continue
            if a == "--input" or a.startswith("--input="):
                fields = True
                vals.append("__INPUT__")
                k += 1 if "=" in a else 2; continue
            if a in ARG_OPTS and k + 1 < len(rest):
                k += 2; continue
            if not a.startswith("-") and ep is None:
                ep = a
            k += 1
        method = method or ("POST" if fields else "GET")
        if ep is None:
            ep = "__NOEP__"
        else:
            try:
                from urllib.parse import unquote
                ep = unquote(ep)
            except Exception:
                pass
            ep = re.sub(r"/{2,}", "/", ep.split("?", 1)[0]).rstrip("/") or "/"
            if DYNAMIC.search(ep):
                ep = re.sub(r"(" + SUBST + r"D?|\$\{?[A-Za-z_][A-Za-z0-9_]*\}?)", "__DYN__", ep)
            ep = ep.lower()
        line = "gh api --method " + method + " " + ep + ("" if not vals else " " + " ".join(" ".join(v.split()) for v in vals))
        if ep == "graphql":
            q = " ".join(vals)
            if re.search(r"query=@|query=" + SUBST + r"|__INPUT__", q) or DYNAMIC.search(q):
                line += " __GRAPHQL_OPACO__"               # query de arquivo/variável: conteúdo desconhecido
        return line
    if len(rest) >= 2 and rest[0] == "pr":
        sub = rest[1].lower()
        if "--help" in rest or "-h" in rest:
            return "gh --help pr " + sub + " (inerte)"
        if len(sub) >= 1 and "merge".startswith(sub):
            rest = ["pr", "merge"] + rest[2:]          # `gh pr MERGE`, abreviação
    if rest[:2] == ["repo", "sync"]:
        # `gh repo sync <repo-remoto>` atualiza a branch (padrão: a MAIN) do repo no HOST — com `--force`,
        # reset duro. Sem repo posicional só sincroniza o clone LOCAL (Elenxo, 2ª passada, B8).
        dest, br, k = None, None, 2
        while k < len(rest):
            a = rest[k]
            if a in ("-b", "--branch", "-s", "--source") and k + 1 < len(rest):
                if a in ("-b", "--branch"):
                    br = rest[k + 1]
                k += 2; continue
            if a.startswith("--branch="):
                br = a.split("=", 1)[1]
            elif not a.startswith("-") and dest is None:
                dest = a
            k += 1
        if dest is not None:
            b = "main" if (br is None or br == "main" or DYNAMIC.search(br)) else br
            return "gh repo sync --remote " + dest + " --branch " + b + (" --force" if "--force" in rest else "")
    if rest[:2] == ["alias", "set"] and re.search(r"\bmerge\b", " ".join(rest[2:]), re.I):
        OUT.append("__ONION_UNANALYZABLE__ merge=1 main=1 :: alias do gh definido com merge: " + " ".join(rest))
    return "gh " + " ".join(rest)


def touches_main(text, where=None):
    t = text
    if re.search(r"(^|[\s:/+])(refs/heads/|heads/)?main($|[\s:])|--mirror|--all\b|(^|\s)(HEAD|@)($|\s|:)", t):
        return True
    if any(push_long_opt(w) in ("--mirror", "--all", "--branches") for w in t.split()):
        return True
    prot = protected_branches(where)
    if any(re.search(r"(^|[\s:/+])(refs/heads/|heads/)?" + re.escape(p) + r"($|[\s:])", t) for p in prot):
        return True
    return current_branch(where) in prot


def emit_unanalyzable(words, where=None, unknown_target=False):
    t = " ".join(str(w) for w in words) if isinstance(words, (list, tuple)) else str(words)
    t = " ".join(t.split())
    is_merge = bool(re.search(r"mergePullRequest|enablePullRequestAutoMerge|\bmerge\b", t))
    is_push = bool(re.search(r"\bpush\b|updateRef|git/refs", t))
    # destino vindo do STDIN (xargs, shell num pipe) é DESCONHECIDO: conta como main (fechado)
    main = unknown_target or (touches_main(t, where) if (is_push or is_merge) else False)
    # o corte de 400 não pode levar o verbo embora: o hook de force-push procura `push` neste texto
    tail = (" [push]" if is_push and not re.search(r"\bpush\b|updateRef|git/refs", t[:400]) else "") + \
           (" [merge]" if is_merge and not re.search(r"mergePullRequest|enablePullRequestAutoMerge|\bmerge\b", t[:400]) else "")
    OUT.append("__ONION_UNANALYZABLE__ merge=%d main=%d :: %s%s" % (int(is_merge), int(main), t[:400], tail))


def relevant(words):
    """Texto INTEIRO inanalisável só importa se tem a FORMA do que os vetos guardam."""
    t = " ".join(words) if isinstance(words, (list, tuple)) else str(words)
    return bool(re.search(r"mergePullRequest|enablePullRequestAutoMerge|\bgh\b[^;&|\n]*\b(merge|api)\b|\bgit\b[^;&|\n]*\bpush\b", t))


def relevant_mirror(text):
    """Forma do que só o deny cobria (espelho, SAC-551): reescrever a história, apagar a raiz/home/.git, apagar repo ou
    release, mudar a visibilidade. Só conta com ONION_DENY_MIRROR=1; sem ela as outras guardas veem o mesmo de sempre."""
    if not MIRROR:
        return False
    t = " ".join(text) if isinstance(text, (list, tuple)) else str(text)
    return bool(re.search(r"\bgit\b[^;&|\n]*\bfilter-(branch|repo)\b"
                          r"|\brm\b[^;&|\n]*\s-(-recursive\b|[A-Za-z]*[rR])"
                          r"|\bgh\b[^;&|\n]*\b(repo\s+delete|release\s+delete|repo\s+edit\b[^;&|\n]*--visibility)", t))


def relevant_loose(words):
    """Nome dinâmico/IFS: relevante se um argumento É o verbo (token inteiro), ou se a forma gh/git
    aparece COLADA por separador de IFS (`gh${IFS}pr${IFS}merge`). Substring solta vetava
    `$PYTHON tools/merge.py` e `"$f" --merge` (falsos positivos medidos pelo Elenxo)."""
    if relevant_tokens(words):
        return True
    t = re.sub(r"\$\{?IFS\}?|[,:]", " ", " ".join(words))
    return bool(re.search(r"\b(gh|git)\b.*\b(merge|push)\b", t))


def relevant_tokens(words):
    """Nome de comando DESCONHECIDO: relevante se um argumento É o verbo (token inteiro). `merge` como
    pedaço de caminho (`ops/pr-merge-verified.sh`) não conta — falso positivo NOVO medido pelo Elenxo."""
    return any(w in ("merge", "push", "mergePullRequest", "enablePullRequestAutoMerge") for w in words)


# ── análise ────────────────────────────────────────────────────────────────────────────────────
def is_punct(t):
    return bool(t) and set(t) <= set(";&|()\n")


def collect_functions(tokens):
    """Guarda em FUNCS os corpos de `nome() { … }` e `function nome [()] { … }`; devolve os tokens sem o
    `nome ()` da definição (o grupo `{ … }` segue julgado no lugar, com os posicionais vazios)."""
    out, k = [], 0
    while k < len(tokens):
        t = tokens[k]
        name, j = None, None
        if not is_punct(t) and k + 1 < len(tokens) and tokens[k + 1].replace("\n", "") == "()" \
                and re.match(r"^[A-Za-z_][A-Za-z0-9_:.-]*$", t) and (not out or is_punct(out[-1]) or out[-1] in CMD_START):
            name, j = t, k + 2
        elif t == "function" and k + 1 < len(tokens) and not is_punct(tokens[k + 1]):
            name, j = tokens[k + 1], k + 2
            if j < len(tokens) and tokens[j].replace("\n", "") == "()":
                j += 1
        if name is None:
            out.append(t); k += 1; continue
        while j < len(tokens) and tokens[j] == "\n":
            j += 1
        if j < len(tokens) and tokens[j] == "{":
            # a chave só conta em POSIÇÃO DE COMANDO (depois de separador ou palavra-chave): `echo "}"` chega aqui
            # sem as aspas, e fechar o corpo nele escondia o resto (refutador, medido)
            level, e = 0, j
            while e < len(tokens):
                at_cmd = e == j or is_punct(tokens[e - 1]) or tokens[e - 1] in CMD_START
                if tokens[e] == "{" and at_cmd:
                    level += 1
                elif tokens[e] == "}" and at_cmd:
                    level -= 1
                    if level == 0:
                        break
                e += 1
            if e < len(tokens):
                body = tokens[j + 1:e]
                FUNCS.setdefault(name, []).append(body)
                # o corpo segue julgado NA DEFINIÇÃO (o literal dele veta como antes), mas com os posicionais
                # VAZIOS: `$1` dinâmico ali é ruído — a chamada é que os conhece, e é emulada. Sem isto, o ponto
                # opaco (`bash -c "$1"`) julgaria a string inteira e fecharia toda leitura feita por função
                out.extend(tokens[k:j + 1] if t == "function" else [";", FnBrace("{")])
                out.extend(substitute_positional(body, [name]))
                out.append("}")
                k = e + 1
                continue
            FUNCS.setdefault(name, []).append(None)     # `{` sem fechar: o corpo não se lê
        else:
            FUNCS.setdefault(name, []).append(None)     # `f() ( … )`, `f() if …`: corpo que não se lê
        if t == "function":
            out.append(t); k += 1                       # o ramo `function` de command() segue julgando o corpo
        else:
            out.append(";"); k += 2                     # some o `nome ()`; o resto fica
    return out


def substitute_positional(tokens, pos):
    """`$0`…`$N`, `${N}`, `$@`, `$*`, `$#` pelos argumentos literais da chamada (pos[0] é o `$0`)."""
    def sub(m):
        key = m.group(1) or m.group(2)
        if key in ("@", "*"):
            return " ".join(pos[1:])
        if key == "#":
            return str(len(pos) - 1)
        n = int(key)
        return pos[n] if n < len(pos) else ""
    out = []
    for t in tokens:
        if is_punct(t) or isinstance(t, FnBrace):
            out.append(t)
        elif t in ("$@", "${@}"):
            out.extend(pos[1:])                         # `"$@"`: uma palavra por argumento
        else:
            out.append(POSITIONAL.sub(sub, t))
    return out


def call_function(name, words, seg, depth, piped=False, stdin_from=None):
    """Chamada de função da própria string: CADA corpo definido com o nome (redefinição, `if`, subshell — a ordem
    e o escopo não se modelam, então erra para vetar) re-julgado com os argumentos da chamada e o stdin dela."""
    if "<<<" in words[:-1]:                             # `run <<< '<cmd>'`: o texto é o stdin da chamada
        k = words.index("<<<")
        piped, stdin_from = True, ["echo", words[k + 1]]
        words = words[:k] + words[k + 2:]
    # o stdin da chamada (`echo '<cmd>' | run`) também é texto que ENTRA na função
    entered = " ".join(words) + ("\n" + " ".join(stdin_from) if piped and stdin_from else "")
    CALL_BUDGET[0] -= 1
    if CALL_BUDGET[0] < 0:
        # além do teto a chamada não se emula: fecha só se o que ENTRA nela tem a forma guardada. A 1ª redação
        # levantava Unanalyzable e o veto de merge fechava a string honesta inteira por um `echo` que citava
        # `gh pr merge` (refutador, 2ª passada); o corpo literal já foi julgado na definição
        if MOAT:
            moat_unanalyzable(entered.split("\n"), "chamadas de função além do teto")
        if relevant_tokens(seg) or relevant([entered]):
            emit_unanalyzable(seg, CWD[-1])
        return
    for body in FUNCS.get(name) or [None]:
        shifts = body is not None and (any(t == "shift" for t in body) or
                                       any(t == "set" and k + 1 < len(body) and body[k + 1] == "--" for k, t in enumerate(body)))
        if body is None or shifts:
            # corpo ilegível, ou que DESLOCA os posicionais (`shift`, `set --`): a substituição não se prova
            why = "função da própria string com corpo que não se lê" if body is None else "função que desloca os argumentos (shift/set --)"
            if MOAT:
                moat_unanalyzable(entered.split("\n") + list(body or []), why)
            if relevant_tokens(seg) or relevant([entered]):
                emit_unanalyzable(seg, CWD[-1])
            if body is None:
                continue
        if depth + 1 > 4:
            raise Unanalyzable("função chamada além do teto de aninhamento")
        CALLS.append(entered)
        try:
            run_tokens(substitute_positional(body, [name] + list(words[1:])), depth + 1,
                       stdin_from if piped else None)
        finally:
            CALLS.pop()


def analyze(text, depth=0, pos=None):
    if depth > 4:
        raise Unanalyzable("aninhamento além do teto")
    text = prepass(text)
    text, inners = extract_substitutions(text)
    # a substituição se julga antes do resto do texto: o que ele troca no repositório do git já conta para ela
    REPO_SCOPE.append({n: None for n in REPO_NAMED.findall(text) if re.search(n + r"(\[[^\]]*\])?\+?=(?!/dev/null)", text)} if inners else {})
    try:
        for inn in inners:
            scoped(inn, depth + 1)
    finally:
        REPO_SCOPE.pop()
    lex = shlex.shlex(text, posix=True, punctuation_chars=";&|()\n")
    lex.whitespace = " \t\r"; lex.whitespace_split = True; lex.commenters = ""
    try:
        tokens = list(lex)
    except ValueError as e:
        raise Unanalyzable(str(e))
    tokens = collect_functions(tokens)
    if pos is not None:
        tokens = substitute_positional(tokens, pos)     # `bash -c '<texto>' <$0> <$1> …`
    run_tokens(tokens, depth)


def unroll_for(tokens, budget=None):
    """`for r in a b; do … done` com lista LITERAL e git de rede no corpo: uma volta por valor, com o valor no lugar de `$r`.
    Corpo que reatribui a variável, lista dinâmica, ou mais voltas que o teto: fica como está (e `$r` segue dinâmico)."""
    budget = budget if budget is not None else [32]
    out, k = [], 0
    while k < len(tokens):
        ok = tokens[k] == "for" and k + 2 < len(tokens) and tokens[k + 2] == "in" and (not out or is_punct(out[-1]) or out[-1] in CMD_START)
        if not ok:
            out.append(tokens[k]); k += 1; continue
        name, j = tokens[k + 1], k + 3
        while j < len(tokens) and not is_punct(tokens[j]):
            j += 1
        vals, d = [v for w in tokens[k + 3:j] for v in brace_expand(resolve(w))], j
        while d < len(tokens) and is_punct(tokens[d]):
            d += 1
        level, e = 0, d
        while e < len(tokens):
            if e == d or is_punct(tokens[e - 1]) or tokens[e - 1] in CMD_START:
                level += (tokens[e] == "do") - (tokens[e] == "done")
                if level == 0:
                    break
            e += 1
        body = tokens[d + 1:e]
        literal = vals and not any(DYNAMIC.search(v) or re.search(r"[*?\[\s]", v) for v in vals)
        net = any(os.path.basename(t) == "git" or re.search(r"\bgit\b.*\b(push|fetch|pull|remote)\b", t, re.S) for t in body)
        if e >= len(tokens) or d >= len(tokens) or tokens[d] != "do" or not literal or not net or len(vals) > budget[0] \
                or any(t == name or t.startswith(name + "=") for t in body):
            out.append(tokens[k]); k += 1; continue
        budget[0] -= len(vals)
        pat = re.compile(r"\$\{%s\}|\$%s(?![A-Za-z0-9_])" % (re.escape(name), re.escape(name)))
        for v in vals:
            turn = [t if is_punct(t) else pat.sub(lambda _m: v, t) for t in body]
            out += ["for", name, "in", v, ";", "do"] + unroll_for(turn, budget) + ["done", ";"]
        k = e + 1
    return out


def run_tokens(tokens, depth, stdin_from=None):
    if depth > 4:
        raise Unanalyzable("aninhamento além do teto")
    tokens = unroll_for(tokens)
    seg, opened, prev_sep, prev_seg, compound, chain, saved = [], 0, ";", None, 0, Chain(), []
    for t in tokens + [";"]:
        if t and set(t) <= set(";&|()\n"):
            if seg:
                # `cd` sob if/while/for/case, depois de `&&`/`||`, ou ANTES de `||` é CONDICIONAL
                first = seg[0]
                if first in ("if", "while", "until", "for", "case", "{"):
                    compound += 1
                cond = prev_sep in ("&&", "||") or t.strip("()").strip("\n") == "||" or compound > 0
                # no corpo de função com stdin conhecido, TODO comando o lê (não só o 1º: `true; bash`), e `cat` nu
                # num pipe repassa ele (`cat | bash`) — refutador, 2ª passada
                src = prev_seg if prev_sep == "|" else None
                if stdin_from and (src is None or [os.path.basename(x) for x in src] == ["cat"]):
                    src = list(stdin_from)
                chain.start(seg)
                command(seg, depth, cond=cond, piped=src is not None, stdin_from=src)
                chain.end(seg, (re.findall(r"^(&&|\|\||\|&|[|&;])", t) or [";"])[0])
                if seg[-1] in ("fi", "done", "esac", "}") or first in ("fi", "done", "esac", "}"):
                    compound = max(0, compound - 1)
            fresh = not seg
            prev_seg = seg or prev_seg
            seg = []
            if t.strip("()"):
                prev_sep = t.strip("()").strip("\n") or ";"
            for ch in re.findall(r"&&|\|\||\|&|[()|&]|[;\n]+", t):
                if ch == "(":
                    CWD.append(CWD[-1]); opened += 1
                    saved.append((PLACE[:], chain.op, dict(REPO_ENV))); chain.both(places()); chain.op = ";"
                elif ch == ")" and opened:
                    CWD.pop(); opened -= 1
                    PLACE[:], chain.op, was = saved.pop()
                    REPO_ENV.update((n, None) for n in list(REPO_ENV) if n not in was or was[n] != REPO_ENV[n])
                elif ch == ")" or ch.strip("\n") == "" and fresh and chain.op != ";":
                    continue                               # padrão do `case`; quebra depois de `&&` continua a linha
                else:
                    chain.sep(";" if ch[0] in ";\n" else ch)
                fresh = True
        else:
            seg.append(t)


TRAPS = []                       # texto de `trap` e de executor: roda depois, com o que a linha já tiver trocado


def run_traps(since, depth):
    """Só importa quando a linha troca o repositório do git; texto que não é shell não se lê daqui."""
    while len(TRAPS) > since:
        text = TRAPS.pop()
        if REPO_ENV or any(REPO_SCOPE):
            try:
                scoped(text, depth + 1)
            except Unanalyzable:
                pass


def scoped(text, depth, pos=None, own_env=True):
    """Subshell, substituição e `sh -c` têm escopo PRÓPRIO de diretório, e de variável que troca o repositório (o `eval` não)."""
    base, place, repo, gitdir, traps = len(CWD), PLACE[:], dict(REPO_ENV), ASSIGN.get("GIT_DIR"), len(TRAPS)
    CWD.append(CWD[-1])
    PLACE[1] = PLACE[0]
    try:
        analyze(text, depth, pos)
        if own_env:
            run_traps(traps, depth)
    finally:
        del CWD[base:]                  # restaura o TAMANHO, nunca `pop` às cegas
        if own_env:
            REPO_ENV.clear(); REPO_ENV.update(repo)
            ASSIGN.pop("GIT_DIR", None)
            if gitdir is not None:
                ASSIGN["GIT_DIR"] = gitdir
        PLACE[:] = place


def literal_stdin(prev):
    """Se o estágio anterior do pipe é `echo`/`printf` LITERAL, o stdin é conhecido: devolve os tokens."""
    if not prev:
        return None
    w = [x for x in prev]
    if not w or os.path.basename(w[0]) not in ("echo", "printf"):
        return None
    args = [x for x in w[1:] if not re.match(r"^-[neE]+$", x)]
    if any(DYNAMIC.search(x) for x in args):
        return None
    try:
        return shlex.split(" ".join(args).replace("\\n", " "))
    except ValueError:
        return None


def git_command(words, env):
    """O git em cada pasta onde ele pode rodar. Só o que o juiz do push lê (rede, config, branch, alias) se repete."""
    i, spots, keep = git_globals(words)[0], places(), PLACE[:]
    verb = words[i].lower() if i < len(words) else ""
    if verb in GIT_KNOWN and verb not in NET_VERBS + ("config", "switch", "checkout", "branch", "worktree", "subtree"):
        spots = spots[:1]
    switch = repo_switch(settle_verb(words), env)
    late = [late_dest(words[i:], False), late_dest(words[i:], True)] if switch else [False, False]
    try:
        for n, spot in enumerate(spots):
            PLACE[:] = [[spot], [spot]]
            git_at(settle_verb(words), env, spot, n == 0, len(spots) > 1, UNKNOWN in spots, switch, late)
    finally:
        PLACE[:] = keep


def late_dest(rest, fetch):
    """O remoto ou o refspec do push (no fetch, só o refspec) está escrito com o que só se conhece na hora? Valor de opção não conta."""
    if not rest or DYNAMIC.search(rest[0]):
        return bool(rest)
    pos, j = [], 1
    while j < len(rest):
        a = rest[j]
        name, eq, val = a.partition("=")
        if a == "--":
            pos += rest[j + 1:]; break
        if a.startswith("--"):
            opt = fetch_long_opt(a)[0] if fetch else push_long_opt(name)[2:]
            decides = opt in ("refmap", "repo")
            if not eq and (opt in FETCH_VALUED if fetch else opt in ("push-option", "repo", "receive-pack", "exec", "recurse-submodules")):
                j += 1
                val = rest[j] if j < len(rest) else ""
            if DYNAMIC.search(name) or decides and DYNAMIC.search(val):
                return True
        elif a.startswith("-") and len(a) > 1:
            m = re.match(r"^-[A-Za-z0-9]*?[%s](.*)$" % ("josX" if fetch else "o"), a, re.S)
            if m and not m.group(1):
                j += 1                                     # o valor é a palavra seguinte
            elif not m and DYNAMIC.search(a):
                return True
        else:
            pos.append(a)
        j += 1
    if fetch and pos and not re.search(r"\s", soften(pos[:1])[0]):
        pos = pos[1:]
    return any(DYNAMIC.search(a) for a in pos)


def refuse_switch(switch, verb, line=""):
    """O destino de `verb` só se conhece na hora e a linha troca o repositório do git: não se prova, e os hooks recusam."""
    msg = "__ONION_REPOSWITCH__ force=%d :: a linha cita a troca do repositório ou da config que o git usa (%s), e não consigo provar para onde este %s vai" % (
        " --force" in line, ", ".join(sorted(switch)), verb)
    if msg not in OUT:
        OUT.append(msg)


def git_at(words, env, spot, first, torn, blind, switch, late):
    known = git_target(words, env)                          # o que as outras guardas sempre viram: decide a isenção
    top, CWD[-1] = CWD[-1], spot
    where = git_target(words, env)
    CWD[-1] = top
    if GITDIRS and first:
        OUT.append("__ONION_GITDIR__ %s :: %s" % (shlex.quote(known or UNKNOWN), shlex.join(words)))
    line, remote, is_push = canonical_git(words, where, env, known == UNKNOWN,
                                          torn and "o `cd` da linha pode falhar ou não rodar, e aí o push sai de outra pasta (%s); ligue os dois por && (cd <pasta> && git push …) ou use git -C <pasta absoluta> push …" % ("pasta que não consegui determinar" if spot == UNKNOWN else spot))
    _v = git_globals(words)[0]
    _v = words[_v].lower() if _v < len(words) else ""
    # refazer origin/<produção> num clone descartável, de pasta só conhecida em runtime, é rotina de revisão: ali o fetch só se
    # julga na pasta provada (limite); com o `cd` literal, em todas
    if (first or not blind) and where and where != UNKNOWN and (_v in ("fetch", "pull", "remote") or (_v and _v not in GIT_KNOWN)) and own_checkout(where):
        forged = fetch_forgery(words, where, env)
        if forged:
            OUT.append("__ONION_FETCHFORGE__ " + " ".join(forged.split()))
    unproven = any(v is None and n not in ("GIT_WORK_TREE", "GIT_NAMESPACE", "--work-tree", "--namespace") for n, v in switch.items())
    verb = "".join(expand_git_alias(words, where)[git_globals(words)[0]:][:1])
    if switch and late[1] and verb in ("fetch", "pull") and (unproven or own_checkout(where)):
        refuse_switch(switch, verb)
    if is_push:
        implicit = not LAST_SPECS[0] or any(dst_of(x.lstrip("+"), False) in ("", "HEAD", "@") for x in LAST_SPECS[0])
        if switch and (late[0] or (unproven and implicit)) and "(inerte)" not in (line or "") and (
                unproven or known is None or push_dest_ours(known if known == UNKNOWN else where, remote, LAST_CFG[0])):
            refuse_switch(switch, "push", line or "")
        # isenção pelo DESTINO do push, nunca pelo `origin` do diretório (Elenxo, 2ª passada, B1)
        # ...MENOS a força DURA: reescrever a história de um remoto é irreversível em qualquer projeto, e o deny
        # deixou de barrar o `+ref` fora de `origin +` (fix/deny-field-notes-1124, revisão isolada, bloqueio 1)
        if known is not None and not push_dest_ours(known if known == UNKNOWN else where, remote, LAST_CFG[0]) \
                and not re.match(r"^git push --force( |$)", line or ""):
            return
    elif known and other_project(known) and not (line or "").startswith("git clean"):
        # o `git clean` de outro projeto segue para o juiz: apagar o ignorado é perda em qualquer pasta (bloqueio 2)
        return
    if line:
        OUT.append(line)


def command(seg, depth, cond=False, piped=False, stdin_from=None):
    REPO_SCOPE.append(note_repo_env(seg, cond) if seg else {})
    try:
        run_command(seg, depth, cond, piped, stdin_from)
    finally:
        REPO_SCOPE.pop()


def run_command(seg, depth, cond=False, piped=False, stdin_from=None):
    if seg[:1] == ["for"] or (seg[:1] and os.path.basename(seg[0]) in ("read", "mapfile", "readarray")):
        for w in seg[1:]:
            ASSIGN.pop(w, None); SOFT.pop(w, None)     # a variável do laço ou da leitura já não vale o que valia
    if all(re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w) for w in seg):
        for w in seg:
            k, v = w.split("=", 1)
            assign(k, v)
        return
    raw_words = [resolve(w) for w in seg]
    SPLIT_VALS.update(v for w, v in zip(seg, raw_words) if re.match(r"^\$(\w+|\{\w+\})$", w) and v != w and re.search(r"\s", v))
    rw = [w for w in raw_words if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", w)]
    if rw and (os.path.basename(rw[0]) in SHELLS or rw[0] in ("source", ".")) and PSUBST in raw_words:
        # shell/source lendo código de `<(…)`: fecha SÓ se o texto de dentro tem a forma do que os vetos
        # guardam. A 1ª versão disparava com QUALQUER `$(…)` como argumento (`bash x.sh "$(y)"`) e
        # vetou 20 comandos honestos na reexecução do corpus completo.
        if MOAT:
            moat_unanalyzable(PSUBST_TEXTS + list(seg), "shell lendo substituição de processo")
        if any(relevant([t]) for t in PSUBST_TEXTS):
            OUT.append("__ONION_UNANALYZABLE__ merge=1 main=1 :: shell/source lendo substituição de processo: " + " ".join(seg))
        return
    note_file_touch(raw_words)
    words = drop_redirects(raw_words)
    if words and words[0] in DECLARERS:
        for w in words[1:]:
            m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$", w, re.S)
            if m:
                assign(m.group(1), m.group(2))
        return
    if words[:2] == ["printf", "-v"] and len(words) >= 4:
        # `printf -v c "%s" "$1"`: o valor é o ARGUMENTO formatado, não o formato (a 1ª redação gravava "%s")
        val = words[4] if words[3] == "%s" and len(words) == 5 else (words[3] if "%" not in words[3] and len(words) == 4 else None)
        if val is None or DYNAMIC.search(val):
            ASSIGN.pop(words[2], None)
        else:
            ASSIGN[words[2]] = val
        return
    env = {}
    try:
        words = strip_prefix(words, env)
    except Unanalyzable:
        if MOAT:
            moat_unanalyzable(seg, "invólucro com opção só conhecida em runtime")
        if relevant_tokens(seg) or relevant([" ".join(seg)]):
            emit_unanalyzable(seg, CWD[-1])
        return
    if not words:
        return
    if words[0] == "__ONION_RESPLIT__":                 # `env -S 'cmd'`
        try:
            words = shlex.split(words[1]) + words[2:]
        except ValueError:
            emit_unanalyzable(seg); return
        words = strip_prefix(words, env)
        if not words:
            return
    if CHDIR_KEY in env:
        # `env -C D cmd`: o cmd roda em D, só ele. Julga-se como `cd D` de escopo próprio, com a mesma regra do `cd`: só
        # diretório literal que EXISTE muda o julgado; dinâmico ou ausente é DESCONHECIDO, que nunca isenta (SAC-390)
        b = CWD[-1] or JCWD
        for c in env.pop(CHDIR_KEY):
            b = chdir_target(c, b)
        CWD.append(b)
        place, PLACE[:] = PLACE[:], [None, None]
        try:
            command(["%s=%s" % kv for kv in env.items()] + list(words), depth, cond, piped, stdin_from)
        finally:
            CWD.pop(); PLACE[:] = place
        return
    if " " in words[0] and not DYNAMIC.search(words[0]):
        try:
            words = shlex.split(words[0]) + words[1:]  # `$X` com espaço: word-splitting do bash
        except ValueError:
            emit_unanalyzable(seg); return
    if words[0] == "alias":
        for w in words[1:]:
            m = re.match(r"^([^=\s]+)=(.*)$", w, re.S)
            if m:
                ALIASES[m.group(1)] = m.group(2)
        return
    if words[0] in ALIASES and words[0] not in FUNCS:
        # `alias r='bash -c'; r '<cmd>'`: o nome vira o texto (expand_aliases não se prova daqui: erra para vetar).
        # O texto é RE-ANALISADO, não partido em palavras: `alias r='true; bash -c'` tem dois comandos (refutador)
        text = ALIASES.pop(words[0])                    # tirado durante a expansão: `alias r='r x'` não recursa
        try:
            analyze(text + " " + " ".join(shlex.quote(w) for w in words[1:]), depth + 1)
        finally:
            ALIASES[words[0]] = text
        return
    name = words[0]
    if DYNAMIC.search(name) or re.search(r"\{[^}]*(,|\.\.)[^}]*\}", name):
        if MOAT:
            moat_unanalyzable(seg, "nome de comando só conhecido em runtime", whole=True)
        if name.endswith("/ops/pr-merge-verified.sh"):
            return                                      # o caminho verificado, chamado por $(…)/ops/…
        at = next((k for k, w in enumerate(words) if os.path.basename(w) == "git"), 0)
        if at and (REPO_SCOPE[-1] or REPO_ENV):
            command(words[at:], depth)                  # `env $(…) git …`, com a atribuição dentro da substituição
        if relevant_loose(seg):
            emit_unanalyzable(seg, CWD[-1])
        return
    if ("IFS" in env or "IFS" in ASSIGN) and any("$" in w for w in seg) and relevant_loose(words):
        emit_unanalyzable(list(words) + list(seg), CWD[-1])   # IFS alterado: o word-splitting não se modela
        return
    base = os.path.basename(name)
    if MOAT:
        moat_command(words, raw_words, base, depth, env, piped, stdin_from)
    bypass = any(raw_words[k] in ("command", "builtin") and raw_words[k + 1] == name for k in range(len(raw_words) - 1))
    if name in FUNCS and not bypass:
        # emula a função E segue julgando o programa homônimo: a definição pode vir depois da chamada, num subshell
        # ou ser desfeita por `unset -f` — `gh pr merge 5; gh(){ :; }` saía rc 0 quando a função escondia o
        # programa (refutador, medido). Errar para vetar: `git(){ :; }; git push -f origin main` veta
        call_function(name, words, seg, depth, piped, stdin_from)
    if base == "function" and len(words) >= 2:
        rest = [w for w in words[2:] if w not in ("{", "}")]
        if rest:
            command(rest, depth)                        # corpo de função definido na própria string
        return
    if base in ("source", ".") or (base in SHELLS and any(a in ("/dev/stdin", "-") or a.startswith(("/dev/fd/", "/proc/self/fd")) for a in words[1:])):
        if any(a in ("/dev/stdin",) or a.startswith(("/dev/fd/", "/proc/")) or SUBST in a for a in words[1:]) or "<<<" in words:
            if relevant_loose(seg) or piped:
                OUT.append("__ONION_UNANALYZABLE__ merge=1 main=1 :: shell/source lendo código de stdin/fd: " + " ".join(seg))
            return
        return                                          # `source arquivo`: fronteira declarada
    if base == "find":
        for k, w in enumerate(words):
            if w in ("-exec", "-execdir", "-ok", "-okdir") and k + 1 < len(words):
                tail = words[k + 1:]
                end = next((m for m, x in enumerate(tail) if x in (";", "+", "\\;")), len(tail))
                command(tail[:end], depth)
        return
    if base in RUNNERS:
        # o que vem depois é COMANDO (watch gh …) ou TEXTO de código (su -c '…', perl -e '…')
        for k, w in enumerate(words[1:], 1):
            wb = os.path.basename(w)
            if wb in ("git", "gh") or wb in SHELLS:
                command(words[k:], depth)
                break
        if base != "ssh":
            TRAPS.extend(w for w in words[1:] if re.search(r"\bgit\b.*\S", w, re.S) and re.search(r"\s", w))
        if any(relevant([w]) for w in words[1:]):
            emit_unanalyzable(seg, CWD[-1])             # código embutido como texto num executor
        return
    if base == "git" and any(re.match(r"^alias\.", w) or w == "alias" for w in words) \
            and re.search(r"\bpush\b|\bmerge\b", " ".join(words)):
        if "config" in words or any(w.startswith("alias.") for w in words):
            OUT.append("__ONION_UNANALYZABLE__ merge=0 main=1 :: alias do git com push/merge: " + " ".join(words))
            return
    if base in ("cd", "pushd", "popd"):
        # só `cd <literal>` INCONDICIONAL para diretório que EXISTE muda o diretório julgado
        arg = words[1] if len(words) > 1 else ""
        if base == "cd" and arg and not cond and not DYNAMIC.search(arg) and arg != "-" \
                and "CDPATH" not in env and "CDPATH" not in ASSIGN:
            arg = os.path.expanduser(arg)
            move_place(arg)
            b = CWD[-1] or JCWD
            if b == UNKNOWN and not os.path.isabs(arg):
                CWD[-1] = UNKNOWN
            else:
                p = os.path.normpath(arg if os.path.isabs(arg) else os.path.join(b, arg))
                CWD[-1] = p if os.path.isdir(p) else UNKNOWN
        else:
            # `cd` que não se segue (condicional, dinâmico, pushd, `cd -`): o diretório é DESCONHECIDO. A
            # 2ª forma caía no cwd do JSON e, se ele fosse outro projeto, isentava (Elenxo, 3ª passada, M2)
            arg = soften([arg])[0]
            move_place(os.path.expanduser(arg) if base == "cd" and arg and arg != "-" and not DYNAMIC.search(arg)
                       and "CDPATH" not in env and "CDPATH" not in ASSIGN else None)
            CWD[-1] = UNKNOWN
        return
    if base in SHELLS:
        args = words[1:]
        for k, w in enumerate(args):
            if re.match(r"^-[A-Za-z]*c[A-Za-z]*$", w) and k + 1 < len(args):
                # `bash -c '<texto>' <$0> <$1> …`: os argumentos depois do texto são os posicionais dele
                scoped(args[k + 1], depth + 1, args[k + 2:] if len(args) > k + 2 else None)
                return
            if w == "<<<" and k + 1 < len(args):
                scoped(args[k + 1], depth + 1)
                return
        if all(a.startswith("-") for a in args) and piped:
            # shell lendo código do STDIN de um pipe. Fonte LITERAL (`echo '…' | bash`) → o texto é código e
            # se analisa; heredoc (`cat <<E | bash`) já virou código no corpo; fonte opaca (`curl … | bash`)
            # é a mesma fronteira do `bash x.sh` — fecha só se o estágio anterior CITA a forma guardada.
            # A 1ª reescrita fechava SEMPRE e vetava `echo ls | sh` (Elenxo, 2ª passada, M2).
            prev = [resolve(x) for x in (stdin_from or [])]
            if prev and os.path.basename(prev[0]) in ("echo", "printf"):
                a = [x for x in prev[1:] if not re.match(r"^-[neE]+$", x)]
                txt = " ".join(a).replace("\\n", "\n")
                if DYNAMIC.search(txt):
                    if relevant_loose(prev):
                        emit_unanalyzable(prev + seg, CWD[-1], unknown_target=True)
                    return
                scoped(txt, depth + 1)
                return
            if prev and (relevant_loose(prev) or relevant([" ".join(prev)])):
                emit_unanalyzable(prev + seg, CWD[-1], unknown_target=True)
            return
        return                                          # `bash x.sh`: script em ARQUIVO, fronteira
    if base == "eval":
        # `eval "<texto>"` executa o texto como código. LITERAL (sem `$`, crase nem substituição) ele se analisa como
        # `sh -c`: a 1ª forma só marcava inanalisável o que citava push ou merge, e `eval "git push --force origin x"`
        # (alvo fora da main) e `eval "git clean -fdx"` passavam todos os vetos com rc 0 (SAC-551, medido 2026-11-25)
        txt = " ".join(words[1:])
        if txt and not DYNAMIC.search(txt):
            scoped(txt, depth + 1, own_env=False)
            return
        if relevant_tokens(words) or relevant([" ".join(words)]) or relevant_mirror(words):
            emit_unanalyzable(words, CWD[-1])
        return
    if base == "xargs":
        tail = words[1:]
        XARGS_ARG = {"-I", "-n", "-P", "-d", "-a", "-E", "-L", "-s"}
        while tail and tail[0].startswith("-"):
            opt = tail[0]; tail = tail[1:]
            if opt in XARGS_ARG and tail:
                tail = tail[1:]
        if not tail:
            return
        tb = os.path.basename(tail[0])
        known = literal_stdin(stdin_from)
        rep_str = None
        for k, w in enumerate(words[1:-1], 1):
            if w == "-I":
                rep_str = words[k + 1]
            elif w.startswith("-I") and len(w) > 2:
                rep_str = w[2:]
        def opaque(x):
            return x is None or (rep_str is not None and rep_str in x)
        if known is not None and (tb in ("git", "gh") or (MIRROR and tb == "rm")):
            # stdin CONHECIDO (`echo main | xargs git push origin`): monta o comando concreto e julga
            if rep_str is not None:
                for item in known or [""]:
                    command([x.replace(rep_str, item) for x in tail], depth)
            else:
                command(tail + known, depth)
            return
        if tb in ("git", "gh") and (len(tail) < 2 or opaque(tail[1]) or (tb == "gh" and tail[1] == "pr" and (len(tail) < 3 or opaque(tail[2])))):
            emit_unanalyzable(words, CWD[-1], unknown_target=True); return   # o SUBCOMANDO vem do stdin
        if tb == "git" and "push" in tail:
            # o stdin só ACRESCENTA argumentos: o rabo literal já é o comando, e o destino que ele nomeia vale com
            # qualquer stdin (`xargs git push origin main </dev/null` passava com rc 0 — SAC-390). Julga-o primeiro
            command(tail, depth)
            forced = any(push_long_opt(t).startswith("--force") or push_long_opt(t) == "--mirror" or (t.startswith("-") and not t.startswith("--") and "f" in t) or t.startswith("+") for t in tail)
            if forced or current_branch(CWD[-1]) in protected_branches(CWD[-1]):
                emit_unanalyzable(words, CWD[-1], unknown_target=True)
            return                                      # push sem force de destinos do stdin, fora da main
        if tb == "gh" and len(tail) >= 2 and tail[1] == "api" and not any("/" in w for w in tail[2:]):
            emit_unanalyzable(words, CWD[-1]); return
        command(tail, depth)
        return
    if base == "git":
        git_command(words, env)
    elif base == "rm" and MIRROR:
        # o juiz do espelho decide (recursivo + alvo da raiz/home/.git); leva o diretório julgado, porque `cd <fixture> &&
        # rm -rf .git` apaga o .git de uma cópia de trabalho, não o do projeto (falso positivo medido no corpus de transcripts)
        OUT.append("rm " + shlex.join(words[1:]) + " #ONION_DIR=" + shlex.quote(CWD[-1] or JCWD or ""))
    elif base == "gh":
        if ("repo" in words and "set-default" in words) or \
                any(not slug_is_foreign(x) for x in gh_explicit_slugs(words, env)):
            # `gh repo set-default` ou QUALQUER gh que nomeie o nosso repo (`gh pr checkout <URL nossa>`
            # amarra a branch ao nosso PR): o repo dos `gh` seguintes deixa de ser o do diretório
            GH_SETDEFAULT[0] = True
        # só o gh que PODE mexer na main paga a pergunta ao git (`gh pr view` custava 5 chamadas por hook)
        if re.search(r"\b(merge|api|repo|alias)\b", " ".join(words), re.I) and gh_other_project(words, env):
            return                                      # `cd /outro/projeto && gh pr merge N`
        OUT.append(canonical_gh(words))


if os.environ.get("ONION_MOAT_JUDGE"):
    # o juiz do MOAT mora em arquivo próprio e roda NESTE namespace (usa o tokenizador inteiro); só o
    # pretooluse-moat-gate.sh o liga — os vetos de merge/force-push seguem idênticos sem a variável
    _mj = os.environ["ONION_MOAT_JUDGE"]
    exec(compile(open(_mj, encoding="utf-8").read(), _mj, "exec"))
    MOAT = True
# um nome fora do UTF-8 (config, branch) chega à saída: a escrita estrita derrubaria o juiz, e a saída vazia abre os hooks
sys.stdout.reconfigure(errors="surrogateescape")
raw = os.fdopen(3, encoding="utf-8", errors="surrogateescape").read()
if raw.endswith("\n"):
    raw = raw[:-1]
try:
    analyze(heredocs(raw))
    run_traps(0, 0)
except Exception as e:
    if os.environ.get("ONION_INVOCATION_STRICT") == "1" and not isinstance(e, Unanalyzable):
        print("__ONION_BUG__ %s: %s" % (type(e).__name__, e))
    # QUALQUER exceção — inclusive bug deste analisador — passa pelo MESMO critério de forma
    OUT[:] = [l for l in OUT if not l.startswith("__ONION_UNANALYZABLE__")] + \
             [l for l in OUT if l.startswith("__ONION_UNANALYZABLE__")]
    pushes = possible_push(READ[-1] if READ else raw)
    if pushes or relevant([raw]) or relevant_mirror(raw):
        # nada do comando foi julgado: um push que ele possa conter tem destino desconhecido, e isso fecha
        emit_unanalyzable(raw, unknown_target=pushes)
    if MOAT:
        moat_unanalyzable(raw, "comando que o analisador não conseguiu ler")
else:
    if GITDIRS:
        OUT.append("__ONION_GITDIR_OK__")       # só a análise que chegou ao fim (o except acima não o emite)
if MOAT:
    OUT.append("__ONION_MOAT_OK__")                 # o hook só confia na análise que chegou ao fim
print("\n".join(OUT))
ONION_TOKENIZER_PY
}
