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
#    propósito no checkout principal de repos sem sessão viva (onion-messaging, onion-vps-vaultwarden).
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
# ENTRADA MALFORMADA / python3 ausente: julga pela forma do texto cru (fecha o descarte inteiro no checkout principal ou
# vindo de subagente, e o descarte/add em massa de subagente no principal). Escape: não há variável; o maestro roda
# fora da sessão.
input=$(cat)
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
WHOLE = {".", ":/", ":/.", "*", ":(top)", ":(top).", "./", "./*"}
DYN = re.compile(r"[$`]|__ONION_SUBST__|__ONION_PSUBST__")

def split(words):
    """palavras depois de `git` e das opções globais -> (verbo, args)"""
    i = 1
    while i < len(words):
        w = words[i]
        if w in ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path") and i + 1 < len(words):
            i += 2; continue
        if w.startswith("-") and w not in ("-h", "--help", "--version"):
            i += 1; continue
        break
    return (words[i] if i < len(words) else ""), words[i + 1:]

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

def classify(verb, args):
    """read | mutate (escrita recuperável) | bulkadd (`add -A`/`.`: põe TUDO no índice, o 1º passo do incidente) |
    discard (descarte de caminho nomeado) | wipe (descarte da árvore inteira)"""
    if DYN.search(verb) or not verb:
        return "bulkadd"                       # verbo que não se lê: para o subagente, conta como o pior que não é wipe
    longs = {a.split("=")[0] for a in args if a.startswith("--")}
    sf = shortflags(args)
    if verb == "reset":
        return "wipe" if longs & {"--hard", "--merge"} else "mutate"
    if verb == "checkout":
        if "f" in sf or "--force" in longs:
            return "wipe"
        p, dashed = paths(args, ("-b", "-B", "--orphan", "--conflict"))
        if any(x in WHOLE for x in p):
            return "wipe"
        return "discard" if dashed and args[args.index("--") + 1:] else "mutate"
    if verb == "restore":
        if (longs & {"--staged"} or "S" in sf) and not (longs & {"--worktree"} or "W" in sf):
            return "mutate"
        p, _ = paths(args, ("-s", "--source"))
        # sem caminho o git recusa o restore; o caminho que vem do stdin (`xargs git restore --`) é nomeado
        return "wipe" if any(x in WHOLE for x in p) else "discard"
    if verb == "switch":
        return "wipe" if ("f" in sf or longs & {"--force", "--discard-changes"}) else "mutate"
    if verb == "clean":
        if "n" in sf or "--dry-run" in longs or "--dry" in longs:
            return "read"
        if not ("f" in sf or "--force" in longs):
            return "read"                      # sem -f o git recusa (clean.requireForce)
        p, _ = paths(args, ("-e", "--exclude"))
        return "wipe" if (not p or any(x in WHOLE for x in p)) else "discard"
    if verb == "stash":
        sv = args[0] if args else ""
        if sv in ("drop", "clear"):
            return "wipe"
        return "read" if sv in ("list", "show") else "mutate"
    if verb in READ:
        return "read"
    if verb == "add":
        p, _ = paths(args, ("--chmod", "--pathspec-from-file"))
        return "bulkadd" if (any(x in WHOLE for x in p) or (("A" in sf or longs & {"--all"}) and not p)) else "mutate"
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

RAW_WIPE = re.compile(r"\bgit\b[^;&|\n]*\b(reset\s[^;&|\n]*--(hard|merge)|checkout\s[^;&|\n]*(\s-f\b|--force|\s(--\s+)?\.(\s|$))|clean\s[^;&|\n]*\s-[A-Za-z]*f|stash\s+(drop|clear)|restore\s[^;&|\n]*\s\.(\s|$)|switch\s[^;&|\n]*(\s-f\b|--force|--discard-changes))")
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
            vs = VARS.get(m.group(1))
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

CD = re.compile(r"(?:^|[;&|(\s])cd\s+(\"[^\"]*\"|\x27[^\x27]*\x27|[^\s;&|()]+)[ \t]*(&&)?")
cds = list(CD.finditer(rawtxt))
_tail = re.sub(r";\s*(done|fi|esac)\b", " ", rawtxt[cds[0].start():]) if cds else ""
chained = bool(cds) and all(m.group(2) for m in cds) and not re.search(r";|\|\||\n", _tail)
_made, _made_rel = set(), set()
for m in re.finditer(r"\b(?:worktree\s+add|mkdir|init|clone)\b((?:[ \t]+[^\s;&|()]+)+)", rawtxt):
    for w in m.group(1).split():
        if not w.startswith("-"):
            for v in expand(w.strip("\"\x27")) or []:
                _made.add(absp(v))
                # o relativo vale de onde o comando estiver; `mkdir -p a/b` cria também `a`
                parts = os.path.normpath(os.path.expanduser(v)).strip("/").split("/")
                for k in range(1, len(parts) + 1):
                    _made_rel.update(("/".join(parts[:k]), "/".join(parts[-k:])))
cd_missing = cd_dynamic = cd_primary = False
_base = hcwd
for m in cds:
    t = m.group(1).strip("\"\x27")
    if t == "-":
        cd_dynamic = True; continue
    vals = expand(t)
    if vals is None:
        cd_dynamic = True; continue
    for v in vals:
        v = os.path.expanduser(v)
        pth = os.path.normpath(v if os.path.isabs(v) else os.path.join(_base, v))
        if os.path.isdir(pth) or pth in _made or os.path.normpath(v).strip("/") in _made_rel:
            _base = pth                     # o relativo seguinte parte daqui (aproximação: ignora o escopo de `( )`)
        if os.path.isdir(pth):
            # só o `cd` que a LIB não segue (com variável) conta aqui: o literal que existe ela já resolveu
            cd_primary = cd_primary or (bool(DYN.search(t)) and primary(os.path.realpath(pth)))
        elif pth not in _made and not os.path.normpath(v).strip("/") in _made_rel:
            cd_missing = True
mk = "mktemp" in rawtxt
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
        verb, args = split(words)
        op = opaque_c(words)
        cl = classify(verb, args)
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

for d, c, opaque in judged:
    if c == "read" or (sub and c not in SUB_BAR) or (not sub and c != "wipe"):
        continue
    if d != UNKNOWN:
        if primary(os.path.realpath(d if os.path.isabs(d) else os.path.join(hcwd, d))):
            verdict("SUB") if sub else (c == "wipe" and verdict("MAIN"))
        continue
    if opaque:
        if c == "wipe" and not mk and primary(os.path.realpath(hcwd)):
            verdict("UNK" if sub else "MAIN")
        continue
    if chained:
        if cd_primary:      # a cadeia entra num checkout principal da casa: julga-se como lugar conhecido
            verdict("SUB") if sub else (c == "wipe" and verdict("MAIN"))
        continue
    if cd_missing and primary(os.path.realpath(hcwd)):
        verdict("UNK") if sub else (c == "wipe" and verdict("MAIN"))
    elif cd_primary:
        verdict("SUB") if sub else (c == "wipe" and verdict("MAIN"))
    elif cd_dynamic and sub and c != "bulkadd" and not mk and primary(os.path.realpath(hcwd)):
        verdict("UNK")
' <<< "$inv" 2>/dev/null) || verdict="ERR"
case "$verdict" in
  MAIN) echo "$MSG_MAIN" >&2; exit 2 ;;
  SUB)  echo "$MSG_SUB" >&2; exit 2 ;;
  UNK)  echo "$MSG_UNK" >&2; exit 2 ;;
  ERR)  shape_judge "O juiz quebrou ao analisar este comando" ;;   # bug do juiz não fecha todo git: cai na forma
esac
exit 0
