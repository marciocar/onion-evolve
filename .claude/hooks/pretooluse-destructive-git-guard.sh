#!/usr/bin/env bash
# PreToolUse(Bash) — git destrutivo no CHECKOUT PRINCIPAL de um repo é barrado com exit 2, antes de executar (SAC-666).
#
# ── O DEFEITO MEDIDO (datado, não suposto) ─────────────────────────────────────────────────────────────────
# 2026-12-02 ~07:40Z: um refutador (subagente, brief "só leitura") teve um `cd` falho e rodou `git add -A` e
# `git reset -q --hard HEAD` no checkout principal do core, em main. O `add -A` pôs os não-rastreados no índice e o
# `reset --hard` os apagou junto com as modificações. Perda líquida zero só porque os blobs soltos do `add -A` existiam.
# O pretooluse-protect-main.sh não barrou porque guarda só force-push e `git clean -x`: `reset --hard` não é vocabulário
# dele, e o deny-mirror declara `reset --hard` como "o que a casa faz todo dia" (em worktree, é).
#
# ── O MERCADO (espiada de 2026-12-03) ──────────────────────────────────────────────────────────────────────
# git-guardrails (mattpocock), destructive_command_guard (dcg, Rust) e cc-safety-net barram o VERBO (`reset --hard`,
# `checkout -- .`, `clean -f`, `restore`) em qualquer lugar, por regex, sem olhar onde roda nem quem roda. Aqui o verbo
# sozinho vetaria o fluxo diário das worktrees (rebase, `reset --hard origin/main` de branch de trabalho, bancadas em
# `mktemp -d`). O que é NOSSO (cunhagem declarada): julgar pelo LUGAR (checkout principal × worktree × pasta temporária),
# pelo diretório resolvido de cada invocação (cwd herdado depois de `cd` falho incluso) e por QUEM roda (subagente).
#
# ── QUEM É SUBAGENTE (medido no payload real, não suposto) ─────────────────────────────────────────────────
# Claude Code 2.1.335 (2026-12-03), `claude -p` num repo descartável com um PreToolUse que só gravava o JSON: o Bash do
# subagente traz `agent_id` e `agent_type` no topo; o da sessão principal não traz nenhum dos dois (a mesma forma que a
# sonda de 2.1.322 viu, docs/evolution/review/feat-agent-brief-helper.md). Campo ausente ou vazio = sessão principal.
#
# ── O QUE É PROTEGIDO ───────────────────────────────────────────────────────────────────────────────────────
# O CHECKOUT PRINCIPAL (o git-dir é o common-dir: não é worktree ligada) de um repo DA CASA: o do projeto da sessão
# (o pai do common-dir de CLAUDE_PROJECT_DIR), um `local_path` do members.yaml do projeto, ou um repo direto na home
# (`~/<nome>`, onde a família mora). Os dois últimos só fora de pasta temporária (/tmp, /var/tmp, /dev/shm, $TMPDIR).
# Worktree ligada (a do agente, as de ~/worktrees), sandbox fundo (`~/.local/share/…`, `~/.claude/jobs/…`) e
# `mktemp -d` seguem livres: o corpus mostrou refutadores clonando sandbox nesses lugares.
#
# ── O QUE VETA ──────────────────────────────────────────────────────────────────────────────────────────────
#  · SESSÃO PRINCIPAL, no checkout principal: o descarte da ÁRVORE INTEIRA — `reset --hard`/`--merge`, `checkout -f`,
#    `checkout [-- ] .` (ou `:/`, `*`), `restore .`, `switch -f`/`--discard-changes`, `clean -f` sem caminho (ou com
#    `.`), `stash drop`/`clear`. Descarte de CAMINHO NOMEADO (`git checkout -- docs/backlog.md`, `git clean -fdq
#    vendor/kg-ssot`) passa: o corpus de transcripts mostra a sessão principal fazendo isso de propósito.
#  · SUBAGENTE, com mais força: também o descarte de caminho nomeado (`checkout -- <p>`, `restore <p>`, `clean -f <p>`)
#    e o `add` EM MASSA (`-A`/`--all` sem caminho, `add .`), o 1º passo do incidente; verbo dinâmico conta como `add`
#    em massa. Commit e `add` de caminho nomeado seguem livres: o corpus mostrou subagentes do core commitando de
#    propósito no checkout principal de repos de adotante sem sessão viva.
#  · CWD HERDADO: a lib não segue o `cd` para pasta que não existe, nem o dinâmico. O juiz re-resolve cada `cd` com as
#    variáveis literais do próprio comando (`T=/x`, `for w in a b`) e a pasta que o comando cria (worktree add, mkdir,
#    git init/clone): `cd` literal para pasta inexistente FALHA com certeza, e o comando é julgado no cwd do JSON;
#    `cd` dinâmico que não se resolve deixa julgar no cwd herdado só o descarte de subagente (salvo `mktemp`);
#    `cd X && …` em cadeia (nada fora dela) não chega ao cwd herdado. `git -C <var>` e `-C ""` idem.
#  · Comando que a lib não conseguiu analisar até o fim, ou juiz que quebrou: julga-se o texto cru pela forma.
#
# ── O QUE NÃO VETA (teto declarado) ────────────────────────────────────────────────────────────────────────
#  · script em arquivo (`bash x.sh`), outra linguagem (python `subprocess`), `eval "$X"` opaco, nome de comando
#    montado em base64: análise estática não fecha indireção arbitrária. É camada de conformidade, não sandbox;
#  · o pré-filtro só chama a lib quando o texto (sem aspas e `\`) contém `git`: `$'\x67it'` passa;
#  · `git -C <dir inexistente>` passa: o git falha antes de tocar em nada;
#  · `cd $X` dinâmico de fora do comando com escrita que não é descarte; a cadeia com `;` fechando bloco é aproximada;
#  · a regra `~/<nome>` não se testa na bancada (ela mora em /tmp); o members.yaml também não (só caminho real).
#  · `cd` condicional para pasta que existe (`git fetch && cd wt; git reset --hard`): se o que vem antes falhar, o reset
#    roda no lugar herdado; `cd X || return` fora de função; `ln -s` criado no próprio comando; `submodule foreach`;
#  · falso positivo aceito: `popd` antes de um git que julga o comando todo no cwd herdado (`pushd wt && git add -A &&
#    popd && git status`), e magia de pathspec fora da lista (exclusão, glob só de curinga, `:/`, `:(top)`).
# Refutador isolado: quatro passadas (achados curados um a um, com caso e mutante na família destructive_git_guard).
# ENTRADA MALFORMADA / python3 ausente: julga pela forma do texto cru (fecha o descarte inteiro no checkout principal ou
# vindo de subagente, e o descarte/add em massa de subagente no principal). Escape: não há variável; o maestro roda
# fora da sessão.
input=$(cat)
{ . "$(dirname "${BASH_SOURCE[0]}")/lib/golden-baton-arm.sh" && onion_golden_arm destructive-git-guard; } 2>/dev/null   # batuta dourada absoluta (SAC-1515)
parsed=$(printf '%s' "$input" | python3 -I -c 'import json,sys
sys.stdout.reconfigure(errors="backslashreplace")
d=json.load(sys.stdin)
d=d if isinstance(d,dict) else {}
ti=d.get("tool_input"); ti=ti if isinstance(ti,dict) else {}
a=d.get("agent_id"); a=a.strip() if isinstance(a,str) else ""
print("1" if a else "0"); print(str(d.get("cwd") or "").replace("\n"," ")); print(str(ti.get("command") or ""))' 2>/dev/null) && nopy=0 || nopy=1
sub=${parsed%%$'\n'*}; rest=${parsed#*$'\n'}; hcwd=${rest%%$'\n'*}; cmd=${rest#*$'\n'}; [ "$cmd" = "$rest" ] && cmd=""
# shellcheck source=lib/invocation-lines.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/invocation-lines.sh"
if [ "$nopy" = 1 ]; then
  hcwd=$(printf '%s' "$input" | onion_json_string_field cwd) || hcwd=""
  cmd=$(printf '%s' "$input" | onion_json_string_field command) || cmd="$input"
  aid=$(printf '%s' "$input" | onion_json_string_field agent_id) || aid=""
  sub=0; [ -n "${aid// /}" ] && sub=1
fi
[ -d "$hcwd" ] || hcwd=$PWD
[ -z "$cmd" ] && exit 0
# pré-filtro: sem `git` no texto (aspas e `\` tiradas) não há o que julgar — poupa a lib em todo Bash
case "$(printf '%s' "$cmd" | tr -d "\"'\\\\")" in *git*) ;; *) exit 0 ;; esac

MSG_MAIN="GUARDA-PRETOOLUSE (SAC-666): descarte da árvore inteira no CHECKOUT PRINCIPAL negado (reset --hard, checkout -- ., checkout -f, restore ., clean -f sem caminho, stash drop/clear). Isso apaga trabalho não commitado de quem vive nesse checkout e não volta. Trabalhe numa worktree (git worktree add) ou num repo de mktemp -d; para descartar um arquivo, nomeie o caminho. Se for deliberado, o maestro roda fora da sessão."
MSG_SUB="GUARDA-PRETOOLUSE (SAC-666): SUBAGENTE não escreve com git no CHECKOUT PRINCIPAL de um repo (add, reset, commit, checkout, restore, clean, stash…). O incidente de 02/12: um cd falho deixou o refutador no checkout principal e o add -A + reset --hard apagou trabalho. Use a sua worktree com git -C <caminho absoluto> (nunca cd), ou um repo de mktemp -d. Leitura (status, log, diff, show, fetch, worktree add) segue livre."
MSG_UNK="GUARDA-PRETOOLUSE (SAC-666): SUBAGENTE com git de escrita num diretório que a análise não prova (cd falho, cd \$VAR ou condicional): se o cd falhar, o comando roda no checkout herdado. Use git -C <caminho absoluto da sua worktree>, sem cd."

shape_judge() {  # <motivo> — sem a análise da lib: julga a forma do texto cru, no cwd do JSON
  flat=$(printf '%s' "$cmd" | tr -d "\"'\\\\")
  primary=0
  gd=$(git -C "$hcwd" rev-parse --absolute-git-dir 2>/dev/null) && cd_=$(git -C "$hcwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) \
    && [ "$gd" = "$cd_" ] && case "$gd" in /tmp/*|/var/tmp/*|/dev/shm/*) ;; *) primary=1 ;; esac
  if grep -qE '(^|[^[:alnum:]_-])git[[:space:]][^;&|]*(reset[[:space:]][^;&|]*--hard|checkout[[:space:]][^;&|]*(-f|--force|[[:space:]]\.([[:space:]]|$))|clean[[:space:]][^;&|]*-[[:alnum:]]*f|stash[[:space:]]+(drop|clear)|restore[[:space:]][^;&|]*[[:space:]]\.([[:space:]]|$))' <<< "$flat"; then
    [ "$primary" = 1 ] || [ "$sub" = 1 ] && { echo "$MSG_MAIN $1: fechado pela forma." >&2; exit 2; }
  fi
  if [ "$sub" = 1 ] && [ "$primary" = 1 ] && grep -qE '(^|[^[:alnum:]_-])git[[:space:]][^;&|]*(add[[:space:]][^;&|]*(-A|--all|[[:space:]]\.([[:space:]]|$))|checkout[[:space:]][^;&|]*[[:space:]]--[[:space:]]|restore[[:space:]]|clean[[:space:]][^;&|]*-[[:alnum:]]*f)' <<< "$flat"; then
    { echo "$MSG_SUB $1: fechado pela forma." >&2; exit 2; }
  fi
  exit 0
}
[ "$nopy" = 1 ] && shape_judge "A análise não rodou (python3 ausente ou JSON ilegível)"

inv=$(ONION_GIT_DIRS=1 ONION_CWD="$hcwd" onion_invocation_lines "$cmd")
verdict=$(ONION_SUB="$sub" ONION_HCWD="$hcwd" ONION_RAW="$cmd" python3 -I -c '
import os, re, shlex, subprocess, sys, tempfile
sub = os.environ["ONION_SUB"] == "1"
hcwd = os.environ["ONION_HCWD"]
UNKNOWN = "__ONION_UNKNOWN_DIR__"
TEMPS = set()
for t in ("/tmp", "/var/tmp", "/dev/shm", os.environ.get("TMPDIR") or "", tempfile.gettempdir()):
    if t:
        TEMPS.add(os.path.realpath(t))

def git(d, *a):
    try:
        r = subprocess.run(["git", "-C", d] + list(a), capture_output=True, text=True, timeout=5)
        return r.stdout.strip() if r.returncode == 0 else ""
    except Exception:
        return ""

def project_primary():
    """O checkout principal do PROJETO da sessão (CLAUDE_PROJECT_DIR pode ser uma worktree: o principal é o pai do common-dir)."""
    pd = os.environ.get("CLAUDE_PROJECT_DIR") or ""
    if not pd:
        return ""
    cd = git(pd, "rev-parse", "--path-format=absolute", "--git-common-dir")
    return os.path.realpath(os.path.dirname(cd)) if cd.endswith("/.git") else ""

def member_paths(pp):
    """`local_path` do members.yaml do projeto (os repos da casa registrados), quando o arquivo existe."""
    out = set()
    try:
        for l in open(os.path.join(pp, "docs/evolution/federation/members.yaml"), encoding="utf-8"):
            m = re.match(r"^\s*local_path:\s*[\x27\"]?([^\x27\"#\s]+)", l)
            if m:
                out.add(os.path.realpath(os.path.expanduser(m.group(1))))
    except OSError:
        pass
    return out

PP = project_primary()
MEMBERS = member_paths(PP) if PP else set()
HOME = os.path.realpath(os.path.expanduser("~"))

_cache = {}
def primary(d):
    """Checkout principal (git-dir == common-dir) de um repo DA CASA: o do projeto da sessão, um `local_path` do
    members.yaml, ou um repo direto na home (`~/<nome>`, onde a família mora). Os dois últimos, fora de pasta
    temporária. Sandbox fundo (`~/.local/share/...`, `~/.claude/jobs/...`) e `mktemp -d` não são da casa."""
    if d in _cache:
        return _cache[d]
    ok = False
    if d and os.path.isdir(d):
        gd = git(d, "rev-parse", "--absolute-git-dir")
        cd = git(d, "rev-parse", "--path-format=absolute", "--git-common-dir")
        top = git(d, "rev-parse", "--show-toplevel")
        if gd and cd and top and os.path.realpath(gd) == os.path.realpath(cd):
            rt = os.path.realpath(top)
            temp = any(rt == t or rt.startswith(t + "/") for t in TEMPS)
            ok = rt == PP or (not temp and (rt in MEMBERS or os.path.dirname(rt) == HOME))
    _cache[d] = ok
    return ok

READ = {"status", "log", "diff", "show", "rev-parse", "ls-files", "ls-tree", "ls-remote", "grep", "blame", "cat-file",
        "for-each-ref", "show-ref", "describe", "merge-base", "rev-list", "shortlog", "name-rev", "check-ignore",
        "check-attr", "var", "version", "help", "count-objects", "fsck", "verify-commit", "verify-tag", "diff-tree",
        "diff-index", "diff-files", "range-diff", "cherry", "whatchanged", "annotate", "fetch", "worktree",
        "--version", "--help", "-h", "show-branch", "check-ref-format", "column", "get-tar-commit-id"}
WHOLE = {".", ":/", ":/.", "*", "**", ":(top)", ":(top).", ":(glob)**", ":(top,glob)**", "./", "./*", ":/*"}
DYN = re.compile(r"[$`]|__ONION_SUBST__|__ONION_PSUBST__")

def split(words):
    """palavras depois de `git` e das opções globais -> (verbo, args, valores de -c, valores de --work-tree)"""
    i, cfg, wt = 1, [], []
    while i < len(words):
        w = words[i]
        if w in ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env", "--attr-source", "--super-prefix") and i + 1 < len(words):
            (cfg if w == "-c" else wt if w == "--work-tree" else []).append(words[i + 1])
            i += 2; continue
        if w.startswith("--work-tree="):
            wt.append(w.split("=", 1)[1])
        if w.startswith("-") and w not in ("-h", "--help", "--version"):
            i += 1; continue
        break
    return (words[i] if i < len(words) else ""), words[i + 1:], cfg, wt

def paths(args, value_opts=()):
    out, skip, after = [], False, False
    for a in args:
        if skip:
            skip = False; continue
        if after:
            out.append(a); continue
        if a == "--":
            after = True; continue
        if a in value_opts:
            skip = True; continue
        if a.startswith("-"):
            continue
        out.append(a)
    return out, after

def shortflags(args):
    s = set()
    for a in args:
        if a == "--":
            break
        if a.startswith("-") and not a.startswith("--"):
            s.update(a[1:])
    return s

# o git aceita a opção longa ABREVIADA quando o prefixo é único (`reset --har`, `switch --discard`, `clean --forc`):
# cada longa se normaliza pelo nome cheio das opções que pesam aqui (refutador isolado, F2)
LONG = {"reset": ("--hard", "--merge", "--keep", "--soft", "--mixed", "--quiet", "--no-quiet", "--recurse-submodules", "--no-recurse-submodules", "--intent-to-add", "--pathspec-from-file", "--pathspec-file-nul", "--no-refresh", "--refresh"),
        "checkout": ("--force", "--quiet", "--progress", "--no-progress", "--ours", "--theirs", "--track", "--no-track", "--guess", "--no-guess", "--detach", "--orphan", "--ignore-skip-worktree-bits", "--merge", "--conflict", "--patch", "--ignore-other-worktrees", "--overwrite-ignore", "--no-overwrite-ignore", "--recurse-submodules", "--no-recurse-submodules", "--overlay", "--no-overlay", "--pathspec-from-file", "--pathspec-file-nul"),
        "switch": ("--force", "--discard-changes", "--create", "--force-create", "--detach", "--guess", "--no-guess", "--quiet", "--progress", "--no-progress", "--merge", "--conflict", "--track", "--no-track", "--orphan", "--ignore-other-worktrees", "--recurse-submodules", "--no-recurse-submodules"),
        "clean": ("--force", "--dry-run", "--quiet", "--exclude", "--interactive"),
        "restore": ("--source", "--patch", "--worktree", "--staged", "--quiet", "--progress", "--no-progress", "--ours", "--theirs", "--merge", "--conflict", "--ignore-unmerged", "--ignore-skip-worktree-bits", "--recurse-submodules", "--no-recurse-submodules", "--overlay", "--no-overlay", "--pathspec-from-file", "--pathspec-file-nul"),
        "read-tree": ("--reset", "--prefix", "--index-output", "--trivial", "--aggressive", "--no-sparse-checkout", "--empty", "--quiet", "--dry-run", "--exclude-per-directory"),
        "checkout-index": ("--all", "--force", "--quiet", "--no-create", "--index", "--stdin", "--temp", "--stage", "--prefix", "--ignore-skip-worktree-bits"),
        "rm": ("--force", "--cached", "--quiet", "--ignore-unmatch", "--sparse", "--dry-run", "--pathspec-from-file", "--pathspec-file-nul"),
        "add": ("--all", "--no-all", "--update", "--dry-run", "--verbose", "--force", "--interactive", "--patch", "--edit", "--intent-to-add", "--refresh", "--ignore-errors", "--ignore-missing", "--sparse", "--chmod", "--pathspec-from-file", "--pathspec-file-nul", "--renormalize", "--no-ignore-removal", "--ignore-removal", "--no-warn-embedded-repo")}

def longs_of(verb, args):
    out = set()
    for a in args:
        if a == "--":
            break
        if a.startswith("--"):
            n = a.split("=")[0]
            full = [k for k in LONG.get(verb, ()) if k.startswith(n)]
            out.add(full[0] if len(full) == 1 else (n if n in full else n))
    return out

_tops = {}
def toplevel(base):
    if base not in _tops:
        _tops[base] = os.path.realpath(git(base, "rev-parse", "--show-toplevel") or base) if base and os.path.isdir(base) else ""
    return _tops[base]

def whole(x, base):
    """o pathspec cobre a árvore inteira? `.`/`:/`/glob, e também o caminho que resolve no topo ou acima (`$PWD`,
    `/caminho/do/repo`, `..` de uma subpasta: refutador isolado, F4)"""
    if x in WHOLE or re.match(r"^:\([^)]*\)(\*\*|\.|/?)$", x):
        return True
    # magia de pathspec que cobre (quase) tudo: exclusão (`:!f`, `:^f`, `:(exclude)f`) e glob só de curinga
    # (`?*`, `:/**`, `:(top)*`, `:(icase)*`): 3ª passada
    if re.match(r"^:(!|\^|\([^)]*\bexclude\b)", x):
        return True
    rest = re.sub(r"^:(\([^)]*\)|/)?", "", x) if x.startswith(":") else x
    if re.match(r"^[*?./]*$", rest) and ("*" in rest or rest in ("", ".", "/", "./")):
        return True
    if base:
        x = re.sub(r"\$\{?PWD\}?|\$\(\s*pwd\s*\)|`\s*pwd\s*`", lambda _: base, x)   # o lugar do próprio git
    if DYN.search(x):
        vals = expand(x)                   # só o valor que o próprio comando dá (`for f in a b`); o de fora é nomeado
        return bool(vals) and any(whole(v, base) for v in vals if not DYN.search(v))
    if not base:
        return False
    top = toplevel(base)
    if not top:
        return False
    q = os.path.realpath(os.path.expanduser(x) if os.path.isabs(os.path.expanduser(x)) else os.path.join(base, x))
    return q == top or top.startswith(q.rstrip("/") + "/")

def classify(verb, args, cfg=(), base=""):
    """read | mutate (escrita recuperável) | bulkadd (`add -A`/`.`: põe TUDO no índice, o 1º passo do incidente) |
    discard (descarte de caminho nomeado) | wipe (descarte da árvore inteira)"""
    for c in cfg:
        # `-c alias.x="reset --hard" x`: o alias se expande e se julga o verbo real (F3); alias de shell não se lê
        am = re.match(r"^alias\.([^=]+)=(.*)$", c, re.S | re.I)
        if am and am.group(1).lower() == verb.lower():
            v = am.group(2).strip()
            try:
                w2 = shlex.split(v)
            except ValueError:
                return "wipe"
            if v.startswith("!") or not w2:
                return "wipe" if v.startswith("!") else "mutate"
            return classify(w2[0], w2[1:] + list(args), [x for x in cfg if x is not c], base)
    if DYN.search(verb) or not verb:
        return "bulkadd"                       # verbo que não se lê: para o subagente, conta como o pior que não é wipe
    longs = longs_of(verb, args)
    sf = shortflags(args)
    W = lambda xs: any(whole(x, base) for x in xs)
    if verb == "reset":
        return "wipe" if longs & {"--hard", "--merge"} else "mutate"
    if verb == "checkout":
        if "f" in sf or "--force" in longs:
            return "wipe"
        p, dashed = paths(args, ("-b", "-B", "--orphan", "--conflict"))
        if dashed and W(args[args.index("--") + 1:]):
            return "wipe"
        if not dashed and any(x in WHOLE for x in p):
            return "wipe"
        # sem `--`: `checkout <árvore> <caminho>` ou `checkout <caminho>` que existe e não é ref descartam o caminho
        # (2ª passada); com -b/-B/--orphan/-t o posicional é ponto de partida
        if not dashed and not (sf & set("bBt") or longs & {"--orphan", "--track", "--detach"}):
            if len(p) >= 2:
                return "wipe" if W(p[1:]) else "discard"
            if len(p) == 1 and base and os.path.exists(os.path.join(base, p[0])) and \
                    not git(base, "rev-parse", "--verify", "-q", p[0] + "^{commit}"):
                return "discard"
        return "discard" if dashed and args[args.index("--") + 1:] else "mutate"
    if verb == "restore":
        if (longs & {"--staged"} or "S" in sf) and not (longs & {"--worktree"} or "W" in sf):
            return "mutate"
        p, _ = paths(args, ("-s", "--source"))
        # sem caminho o git recusa o restore; o caminho que vem do stdin (`xargs git restore --`) é nomeado
        return "wipe" if W(p) else "discard"
    if verb == "switch":
        return "wipe" if ("f" in sf or longs & {"--force", "--discard-changes"}) else "mutate"
    if verb == "clean":
        if "n" in sf or "--dry-run" in longs:
            return "read"
        noforce = any(re.match(r"^clean\.requireforce=(false|no|off|0)$", c, re.I) for c in cfg)
        if not ("f" in sf or "--force" in longs or noforce):
            return "read"                      # sem -f o git recusa (clean.requireForce)
        p, _ = paths(args, ("-e", "--exclude"))
        return "wipe" if (not p or W(p)) else "discard"
    if verb == "stash":
        sv = args[0] if args else ""
        if sv in ("drop", "clear"):
            return "wipe"
        return "read" if sv in ("list", "show") else "mutate"
    if verb == "read-tree":
        return "wipe" if ("u" in sf and ("--reset" in longs or "m" in sf)) else "mutate"
    if verb == "checkout-index":
        if "f" in sf or "--force" in longs:
            return "wipe" if ("a" in sf or "--all" in longs) else "discard"
        return "mutate"
    if verb == "rm":
        p, _ = paths(args, ("--pathspec-from-file",))
        if "--cached" in longs:
            return "mutate"
        if W(p):
            return "wipe"
        return "discard" if ("f" in sf or "--force" in longs) else "mutate"
    if verb in READ:
        return "read"
    if verb == "add":
        p, _ = paths(args, ("--chmod", "--pathspec-from-file"))
        return "bulkadd" if (W(p) or (("A" in sf or longs & {"--all"}) and not p)) else "mutate"
    if verb == "branch":
        return "mutate" if (sf & set("dDmMcCf") or longs & {"--delete", "--move", "--copy", "--force",
                            "--set-upstream-to", "--unset-upstream", "--edit-description"}) or [a for a in args if not a.startswith("-")] and not (longs & {"--list", "--contains", "--merged", "--no-merged", "--points-at"} or "l" in sf) else "read"
    if verb == "tag":
        return "read" if (not args or "l" in sf or longs & {"--list", "--contains", "--points-at", "--merged", "--no-merged"}) else "mutate"
    if verb == "config":
        return "read" if (longs & {"--get", "--get-all", "--get-regexp", "--list", "--show-origin", "--show-scope", "--get-urlmatch"} or "l" in sf) else "mutate"
    if verb == "remote":
        return "read" if (not args or args[0] in ("-v", "--verbose", "show", "get-url")) else "mutate"
    if verb == "reflog":
        return "mutate" if args and args[0] in ("delete", "expire") else "read"
    if verb == "notes":
        return "read" if (not args or args[0] in ("list", "show")) else "mutate"
    if verb == "symbolic-ref":
        return "read" if len([a for a in args if not a.startswith("-")]) <= 1 and "-d" not in args and "--delete" not in args else "mutate"
    return "mutate"

RAW_WIPE = re.compile(r"\bgit\b[^;&|\n]*(\balias\.|\b(reset\s[^;&|\n]*--(h[a-z]*|m[e][a-z]*)\b|checkout\s[^;&|\n]*(\s-[a-zA-Z]*f\b|--fo[a-z]*|\s(--\s+)?\.(\s|$))|clean\s[^;&|\n]*\s-[A-Za-z]*f|clean\.requireforce|stash\s+(drop|clear)|restore\s[^;&|\n]*\s\.(\s|$)|switch\s[^;&|\n]*(\s-f\b|--fo[a-z]*|--d[a-z]*)|read-tree\s[^;&|\n]*-u|checkout-index\s[^;&|\n]*-[a-z]*f|rm\s[^;&|\n]*-[a-z]*r[a-z]*\s+[^;&|\n]*\.(\s|$)))", re.I)
RAW_WRITE = re.compile(r"\bgit\b[^;&|\n]*\b(add\s[^;&|\n]*(-A|--all|\s\.(\s|$))|checkout\s[^;&|\n]*\s--\s|restore\s|clean\s[^;&|\n]*\s-[A-Za-z]*f)")

# DIRETÓRIO DESCONHECIDO: de onde veio? A lib marca desconhecido o `cd` que não segue (pasta inexistente, `cd $X`
# dinâmico, condicional). Aqui se re-resolve cada `cd` do texto, expandindo as variáveis LITERAIS do próprio comando
# (`T=/x/y`, e os valores de `for w in a b; do`):
#  · pasta que não existe e que o comando não cria (worktree add, mkdir, git init/clone) → o `cd` FALHA com certeza e
#    o shell fica no cwd do JSON: é o incidente de 02/12. Julga-se o cwd herdado, com a força de quem roda;
#  · pasta que existe ou que o comando cria → o lugar é conhecido; se é checkout principal da casa, conta como tal;
#  · `cd` que não se resolve (variável de `$(…)`, de fora do comando) → só o subagente com DESCARTE INTEIRO é julgado
#    no cwd herdado (se `$X` vier vazio ou falhar, é lá que roda), salvo comando que cria a pasta com `mktemp`;
#  · `cd X && …` encadeado (todo `cd` seguido de `&&`, sem `;`, `||` nem quebra de linha depois do 1º, exceto o `;`
#    que fecha bloco): se o `cd` falhar a cadeia para, e nada roda no lugar herdado.
# `git -C <dinâmico>` (ou `-C` vazio vindo de `"$1"` de função) e o texto inanalisável são OPACOS: só o descarte inteiro é
# julgado no cwd herdado (`git -C ""` roda nele), salvo `mktemp`.
rawtxt = os.environ.get("ONION_RAW", "")
VARS = {}
for m in re.finditer(r"(?:^|[;&|\s(])([A-Za-z_]\w*)=(\"[^\"`()]*\"|\x27[^\x27]*\x27|[^\s;&|()`\x27\"]+)(?=[\s;&|)]|$)", rawtxt):
    VARS.setdefault(m.group(1), set()).add(m.group(2).strip("\"\x27"))
for m in re.finditer(r"\bfor\s+([A-Za-z_]\w*)\s+in\s+([^;\n]*?)\s*(?:;|\n)\s*do\b", rawtxt):
    vals = [w.strip("\"\x27") for w in m.group(2).split()]
    if vals and not any(DYN.search(v) for v in vals):
        VARS.setdefault(m.group(1), set()).update(vals)

def expand(t):
    """lista de valores concretos de `t`, ou None quando uma variável não é literal do próprio comando"""
    out = [t]
    for _ in range(5):
        nxt, changed = [], False
        for x in out:
            m = re.search(r"\$\{?([A-Za-z_]\w*)\}?", x)
            if not m:
                nxt.append(x); continue
            vs = VARS.get(m.group(1)) or ({os.environ[m.group(1)]} if m.group(1) in ("HOME", "USER") and os.environ.get(m.group(1)) else None)
            if not vs:
                return None
            changed = True
            nxt.extend(x[:m.start()] + v + x[m.end():] for v in vs)
        out = nxt
        if not changed:
            break
    return None if any(DYN.search(x) for x in out) else out

def absp(x):
    x = os.path.expanduser(x)
    return os.path.normpath(x if os.path.isabs(x) else os.path.join(hcwd, x))

# `cd`, `pushd` e `popd` (refutador isolado, F1). Guardado = seguido de `&&` (nada fora da cadeia) ou de `|| exit`,
# ou o comando liga `set -e` antes: se o `cd` falhar, nada roda no lugar herdado (F7).
# `cd`, `pushd`, `popd` (F1), também com opção (`cd -P`, `cd --`). O `cd` depois do último git não pesa (`pushd X; git …;
# popd`: 2ª passada). Guardado = se ele falhar, nada roda no lugar herdado: `&&` com o resto na cadeia, `|| exit`, ou o
# `set -e` ligado antes e o `cd` simples (não sob if/while/until/!, nem seguido de `||`/`&&`, que desligam o errexit).
CD = re.compile(r"(?:^|[;&|(\s{])(cd|pushd|popd)\b[ \t]*(?:(?:-[LPe@]+|--)[ \t]+)*(\"[^\"]*\"|\x27[^\x27]*\x27|[^\s;&|()]*)")
_unq = re.sub(r"(<<-?\s*[\x27\"]?(\w+)[\x27\"]?[^\n]*\n)(.*?\n)(\s*\2\s*(?:\n|$))",
              lambda q: q.group(1) + re.sub(r"[^\n]", "x", q.group(3)) + q.group(4), rawtxt, flags=re.S)   # corpo de heredoc é dado
_unq = re.sub(r"\"[^\"]*\"|\x27[^\x27]*\x27", lambda q: "\"" + "x" * (len(q.group()) - 2) + "\"", _unq)
cds = [m for m in CD.finditer(rawtxt) if re.search(r"\bgit\b", rawtxt[m.end():])]
_first = cds[0].start() if cds else len(rawtxt)
_sets = re.findall(r"(?:^|[;\n&])\s*set\s+([-+])(?:[a-zA-Z]*e[a-zA-Z]*|o\s+errexit)\b", _unq[:_first])
set_e = bool(_sets) and _sets[-1] == "-"          # o último manda (`set -e; set +e` desliga)
_tail = re.sub(r";\s*(done|fi|esac)\b|\|\|[ \t]*exit\b", " ", _unq[_first:])
# a cadeia `cd X && …` guarda o que está NELA; depois da 1ª quebra (`;`, `||`, linha) o git roda mesmo com o cd falho:
# guardada se ali não há git destrutivo (`worktree add …; cd wt && git reset --hard; ls`)
# a quebra se acha no texto com aspas mascaradas (mesmo comprimento do cru); o trecho se lê no CRU, com as aspas
# originais (`"git" reset --hard` escapava do texto mascarado: 5ª passada)
_brk = re.search(r"(?:;|\n)(?!\s*(?:done|fi|esac)\b)|\|\|(?![ \t]*exit\b)", _unq[_first:])
def _tail_destructive(txt):
    """há git que não é leitura no trecho? Lido pelo split/classify de verdade, não por regex (4ª passada: `checkout -f`,
    `clean -fd`, `add .` escapavam). Na dúvida (não se parte, verbo dinâmico), sim."""
    for seg in re.split(r";|\n|&&|\|\||\||&|\(|\)|\bdo\b|\bthen\b|\belse\b", txt):
        try:
            ws = shlex.split(seg)
        except ValueError:
            return True
        for i, w in enumerate(ws):
            if re.search(r"(^|/)(ba|z|da)?sh$", w) and i + 2 < len(ws) and ws[i + 1] == "-c":
                if _tail_destructive(ws[i + 2]):     # `sh -c "git reset --hard"`
                    return True
                break
            if re.search(r"(^|/|\\)git$", w):
                verb, args, cfg, _ = split(ws[i:])
                if classify(verb, args, cfg, "") != "read":
                    return True
                break
    return False

_and_ok = not _brk or not _tail_destructive(rawtxt[_first + _brk.end():])
cd_bg = False   # `cd X &` ou `cd X | …`: o cd roda num subshell e o git, no lugar herdado (a lib o segue: 2ª passada)

def guarded(m):
    global cd_bg
    rest = _unq[m.end():]
    op = re.match(r"[ \t]*(&&|\|\||\||&|)", rest).group(1)
    # o job do `cd` termina no `;`/quebra/`&` de fora de parênteses, ou no `)` que fecha o grupo onde ele está
    depth, end, bg = 0, len(rest), None
    for i, ch in enumerate(rest):
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth < 0:
                end = i; break
        elif depth == 0 and ch in ";\n":
            end = i; break
        elif depth == 0 and ch == "&" and rest[i - 1:i] not in ("&", ">") and rest[i + 1:i + 2] not in ("&", ">"):
            bg = i; break
        elif depth == 0 and ch == "|" and op == "|":
            bg = i; break
    if bg is not None:
        # o cd foi para um subshell (`cd X &`, `cd X | …`): o git que vem DEPOIS dele roda no lugar herdado, salvo o
        # que diz o lugar por extenso (`-C`, `--git-dir`, `--work-tree`)
        after = rawtxt[m.end() + bg + 1:]
        # só o lugar ABSOLUTO conta como dito por extenso (`-C .` é o lugar herdado: 4ª passada)
        if re.search(r"\bgit\b(?![^;&|\n]*\s(?:-C\s+|--git-dir[=\s]|--work-tree[=\s])[\"\x27]?[/~])", after):
            cd_bg = True
        return False
    if op == "&&":
        return _and_ok
    if op == "||":
        return bool(re.match(r"[ \t]*\|\|[ \t]*exit\b", rest))
    return set_e and not re.search(r"(?:\bif|\bwhile|\buntil|\belif|!)\s*$", _unq[:m.start() + 1].rstrip())

_guards = [guarded(m) for m in cds]
chained = bool(cds) and all(_guards)
# pasta criada pelo próprio comando ANTES do `cd` (worktree add, mkdir, git init/clone): ainda não existe na hora do
# hook e existirá na hora do `cd`. Criada DEPOIS não conta (`cd /x; mkdir /x; …`: F6)
_made = []   # (posição, absoluto, relativos)
for m in re.finditer(r"\b(?:worktree\s+add|mkdir|init|clone)\b((?:[ \t]+[^\s;&|()]+)+)", rawtxt):
    for w in m.group(1).split():
        if not w.startswith("-"):
            for v in expand(w.strip("\"\x27")) or []:
                parts = os.path.normpath(os.path.expanduser(v)).strip("/").split("/")
                rel = set()
                for k in range(1, len(parts) + 1):
                    rel.update(("/".join(parts[:k]), "/".join(parts[-k:])))
                _made.append((m.start(), absp(v), rel))

def made_before(pos, pth, v):
    """a pasta é criada pelo comando. Basta o nome: quem decide é a guarda do próprio cd (exigida no uso), e com ela a
    ordem e o elo entre criação e cd não mudam nada (se o cd falhar, nada destrutivo roda depois dele)"""
    key = os.path.normpath(v).strip("/")
    return any(pth == ab or key in rel for mp, ab, rel in _made)

cd_missing = cd_dynamic = cd_primary = cd_made = cd_ok = False
_base = hcwd
_moved = False   # um cd anterior já tirou o shell do cwd herdado: o cd que falha depois deixa o shell LÁ, não no herdado

def _top_level(m):
    """o cd roda de certo no shell do comando: abre uma instrução (nada antes dele desde `;`/linha), fora de `( )`,
    `$( )`, `{ }` e de if/while/until/for/case, e não vai para fundo nem pipe. Só esse move o shell (5ª passada:
    `(cd /tmp); cd /nope; git reset --hard` e `if false; then cd /tmp; fi; …` passavam)"""
    pre = _unq[:m.start(1)]
    if not re.search(r"(?:^|[;\n])\s*$", pre):
        # `x && cd /p`: se o x falhar o cd não roda; move só se depois da quebra da instrução nada destrutivo roda
        if not re.search(r"&&\s*$", pre):
            return False
        brk = re.search(r";|\n|\|\|", _unq[m.end():])
        if brk and _tail_destructive(rawtxt[m.end() + brk.end():]):
            return False
    if pre.count("(") != pre.count(")") or pre.count("{") != pre.count("}"):
        return False
    opened = len(re.findall(r"\b(?:if|while|until|for|case)\b", pre))
    closed = len(re.findall(r"\b(?:fi|done|esac)\b", pre))
    if opened != closed:
        return False
    return re.match(r"[ \t]*(\||&(?!&))", _unq[m.end():]) is None
for m in cds:
    verb_cd, t = m.group(1), m.group(2).strip("\"\x27")
    if verb_cd == "popd" or t == "-" or (verb_cd in ("cd", "pushd") and m.group(2) in ("\"\"", "\x27\x27")):
        cd_missing = True                   # volta ao anterior, ou `cd ""` que não sai do lugar: o cwd herdado
        continue
    if t == "":
        t = "~"                             # `cd` sozinho vai para a home
    vals = expand(t)
    if vals is None:
        cd_dynamic = True; continue        # o dinâmico não move: `cd "$NADA"` não sai do lugar
    for v in vals:
        v = os.path.expanduser(v)
        pth = os.path.normpath(v if os.path.isabs(v) else os.path.join(_base, v))
        if os.path.isdir(pth):
            _base = pth                     # o relativo seguinte parte daqui (aproximação: ignora o escopo de `( )`)
            _moved = _moved or _top_level(m)
            # o lugar onde a sequência de `cd` TERMINA decide (o último manda): primário da casa, ou outro lugar
            cd_primary = cd_made = cd_ok = False
            if primary(os.path.realpath(pth)):
                cd_primary = True
            else:
                # pasta que existe e não é da casa. A lib marca desconhecido o `cd` literal depois de `&&` (condicional);
                # se o que vem antes falhar, o que está fora da cadeia roda no lugar herdado: teto declarado
                cd_ok = True
        elif made_before(m.start(), pth, v) and _guards[cds.index(m)]:
            # a pasta nasce no comando E o próprio cd é guardado: se a criação falhar, o cd não roda e nada roda no
            # lugar herdado (sem a guarda do cd, o git depois do `;` cairia no principal: 4ª passada)
            _base = pth; cd_primary = cd_ok = False; cd_made = True
            _moved = _moved or _top_level(m)
        elif not _moved:
            cd_missing = True
mk = bool(re.search(r"\$\(\s*mktemp\b", rawtxt))   # só a pasta que vem de `$(mktemp …)`, não a palavra solta (F5)
_empty_c = re.search(r"-C\s*(\"\"|\x27\x27)(\s|$)", rawtxt)

def opaque_c(words):
    """`git -C <dinâmico>` ou `-C` vazio que não está escrito assim no texto (veio de `"$1"`). Devolve None (não é
    opaco), a lista de lugares concretos (a variável é literal do próprio comando: `P=$S/proj; git -C $P …`) ou True."""
    for i, w in enumerate(words[:-1]):
        a = words[i + 1]
        if w == "-C" and DYN.search(a):
            vals = expand(a)
            return [absp(v) for v in vals] if vals else True
        if w == "-C" and a == "" and not _empty_c:
            return True
    return None

lines = sys.stdin.read().split("\n")
ok = "__ONION_GITDIR_OK__" in lines
judged = []   # (dir, classe, opaco)
for l in lines:
    m = re.match(r"^__ONION_GITDIR__ (.+?) :: (.*)$", l)
    if m:
        try:
            d = shlex.split(m.group(1))[0]; words = shlex.split(m.group(2))
        except ValueError:
            d, words = UNKNOWN, m.group(2).split()
        verb, args, cfg, wts = split(words)
        op = opaque_c(words)
        base = d if (d != UNKNOWN and not DYN.search(d)) else hcwd
        cl = classify(verb, args, cfg, base if os.path.isabs(base) else os.path.join(hcwd, base))
        # `--work-tree <dir>` e `GIT_WORK_TREE=<dir>`: é a árvore DELA que o descarte apaga (F6, 2ª passada)
        for wv in wts + sorted(VARS.get("GIT_WORK_TREE", ())):
            vals = expand(wv) if DYN.search(wv) else [wv]
            judged.extend((absp(x), cl, False) for x in vals) if vals else judged.append((UNKNOWN, cl, True))
        if isinstance(op, list):
            judged.extend((x, cl, False) for x in op)
            continue
        if op or DYN.search(d):
            d = UNKNOWN
        judged.append((d, cl, bool(op)))
    elif l.startswith("__ONION_UNANALYZABLE__"):
        t = l.split(" :: ", 1)[-1]
        if RAW_WIPE.search(t):
            judged.append((UNKNOWN, "wipe", True))
        elif RAW_WRITE.search(t):
            judged.append((UNKNOWN, "discard", True))
if not ok:
    raw = re.sub(r"[\x27\"\\\\]", "", rawtxt)
    if RAW_WIPE.search(raw):
        judged.append((UNKNOWN, "wipe", True))
    elif RAW_WRITE.search(raw):
        judged.append((UNKNOWN, "discard", True))

def verdict(why):
    print(why); sys.exit(0)

SUB_BAR = {"wipe", "discard", "bulkadd"}

def hit(c, where, why):
    """o lugar é checkout principal da casa? então veta com a força de quem roda"""
    if primary(os.path.realpath(where)):
        verdict(why) if sub else (c == "wipe" and verdict("MAIN"))

for d, c, opaque in judged:
    if c == "read" or (sub and c not in SUB_BAR) or (not sub and c != "wipe"):
        continue
    if cd_bg:
        hit(c, hcwd, "UNK")
    if d != UNKNOWN:
        hit(c, d if os.path.isabs(d) else os.path.join(hcwd, d), "SUB")
        continue
    if opaque:
        if c == "wipe" and not mk:
            hit(c, hcwd, "UNK")
        continue
    if chained:
        if cd_primary:      # a cadeia entra num checkout principal da casa por variável
            verdict("SUB") if sub else (c == "wipe" and verdict("MAIN"))
        continue
    if cd_missing:
        hit(c, hcwd, "UNK")
    elif cd_primary:
        verdict("SUB") if sub else (c == "wipe" and verdict("MAIN"))
    elif cd_dynamic:
        if sub and c != "bulkadd" and not mk:
            hit(c, hcwd, "UNK")
    elif cd_made or cd_ok:
        continue
    else:
        # diretório desconhecido que nenhum `cd`/`pushd`/`popd` do texto explica: fecha-se no cwd herdado
        hit(c, hcwd, "UNK")  # F1: desconhecido que nenhum cd explica
' <<< "$inv" 2>/dev/null) || verdict="ERR"
case "$verdict" in
  MAIN) echo "$MSG_MAIN" >&2; exit 2 ;;
  SUB)  echo "$MSG_SUB" >&2; exit 2 ;;
  UNK)  echo "$MSG_UNK" >&2; exit 2 ;;
  ERR)  shape_judge "O juiz quebrou ao analisar este comando" ;;   # bug do juiz não fecha todo git: cai na forma
esac
exit 0
