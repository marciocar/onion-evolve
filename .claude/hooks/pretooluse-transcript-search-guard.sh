#!/usr/bin/env bash
# PreToolUse(Bash|Grep) — TRAVA DE BUSCA SEM TETO SOBRE TRANSCRITOS (SAC-1246).
#
# ── O DEFEITO MEDIDO (2026-12-14) ─────────────────────────────────────────────────────────────────────────
# Um ugrep órfão, filho de uma tarefa de fundo que estourou o tempo, varreu ~2 GB de transcritos de uma pasta
# ~/.claude*/projects a ~195% de CPU por mais de 20 minutos, e a carga da VPS compartilhada chegou a 36. Carga alta
# sustentada rende punição do provedor. Nenhuma guarda barrava: o memory-write-guard julga ESCRITA na memória, o
# bash-empty-result-guard é PostToolUse (anota depois) e o env-guard julga o .env.
#
# ── O QUE VETA (exit 2, antes de executar) ────────────────────────────────────────────────────────────────
#  · Bash: `grep`/`egrep`/`fgrep` recursivo (-r, -R, --recursive, -d recurse), `rg`, `ugrep`/`ug`, `ag`, e
#    `find <projects> … -exec <busca>`, cujo alvo é uma pasta `.claude*/projects` (ou o `$CLAUDE_CONFIG_DIR/projects`)
#    ou um subdiretório dela, SEM `timeout` entre os invólucros da busca. Glob ali dentro (`*/*.jsonl`) conta como
#    pasta, com ou sem recursão: são todos os transcritos do mesmo jeito. A pasta ACIMA (`~/.claude*` com projects
#    dentro, ou a própria HOME) também veta com recursão: ela atravessa os mesmos transcritos (passada isolada do #1896).
#    `timeout 0` desliga o teto e não conta como teto; `rgrep` é grep recursivo. Da HOME, `rg`/`ag`/`ugrep` só
#    vetam com `--hidden` (`-.`, `-uu`): sem ele não entram em pasta oculta (medido com rg na re-revisão).
#  · Grep (a ferramenta nativa, que não aceita teto): `path` que é uma pasta de transcritos.
# ── O QUE PASSA ───────────────────────────────────────────────────────────────────────────────────────────
#  · a busca com `timeout` em qualquer posição dos invólucros (`timeout 30 nice -n 19 grep -r …`,
#    `nice -n 19 timeout -k 5 30 rg …`, `timeout 30 bash -c 'grep -r …'`);
#  · o transcrito ÚNICO (arquivo que existe, ou `.jsonl` sem glob), que é a forma recomendada;
#  · o caminho fora de projects; o `grep` não recursivo numa pasta (só dá erro); `rg --files` (lista nomes);
#  · a auto memory em `projects/<proj>/memory/` (arquivos .md pequenos, não transcritos), no Bash e no Grep;
#  · o texto que só CITA a forma: mensagem de commit, `echo`, corpo de heredoc lido por quem não é shell, e o
#    PADRÃO de busca que contém o caminho (`grep -rn "$HOME/.claude/projects" docs/`).
# ── TETO DECLARADO (lista de formas não fecha contra a língua do shell; é camada de conformidade) ─────────
#  · script em arquivo (`bash x.sh`), outra linguagem (`python3 -c`), variável vinda de fora da string;
#  · `zgrep`, `git grep --no-index`, leitor que não é busca sobre o glob (`cat`/`jq`/`awk … | grep`), laço `for`
#    sobre o glob, `find -exec sh -c '…'`, `timeout` por arquivo dentro do `-exec`, nome de comando em variável;
#  · na pasta-pai, a exclusão explícita (`--exclude-dir=projects`, `-g '!projects'`) não é lida: veta igual;
#  · a ferramenta Grep sem `path` numa sessão aberta na HOME veta (supõe que ela entra em pasta oculta: NÃO MEDIDO);
#  · `ag` e `ugrep` pulando pasta oculta por padrão é suposição (só o rg foi medido);
#  · pasta acima da HOME (`grep -r x /home`, `/`); aspas ANSI-C com aspa escapada (`$'it\'s'`) derrubam o tokenizador
#    para o modo degradado, que veta pela forma (falso positivo se o caminho estiver num comentário com grep);
#  · `find <projects> | xargs grep …` (o alvo chega pelo stdin) e `$(…)` dentro de corpo de heredoc sem aspas;
#  · um dígito de redirecionamento antes das opções (`grep 2>/dev/null -r PADRÃO …`) desalinha o padrão;
#  · ESCOPO: o `cd` é seguido em ordem e sem escopo de subshell;
#  · o órfão que a tarefa de fundo do Claude Code deixa viver quando estoura é do HARNESS, não deste hook.
# Sem python3 ou com JSON ilegível: julga o texto cru pela forma (ferramenta de busca + caminho de projects, sem
# `timeout` e sem `.jsonl` único) e fecha só nela. Escape: envolver em `timeout`; não há variável de bypass.
set -uo pipefail
input=$(cat 2>/dev/null) || exit 0
[ -n "${input}" ] || exit 0
{ . "$(dirname "${BASH_SOURCE[0]}")/lib/golden-baton-arm.sh" && onion_golden_arm transcript-search-guard; } 2>/dev/null   # batuta dourada absoluta (SAC-1515)

MSG_TAIL="Forma certa: só o transcrito desta sessão, com teto — \`timeout -k 5 30 nice -n 19 grep -n PADRÃO ~/.claude/projects/<pasta>/<sessão>.jsonl\`. Se precisar da pasta, envolva a busca em \`timeout -k 5 30 nice -n 19 …\`. (SAC-1246: um ugrep órfão varreu ~2 GB de transcritos por 20+ min e a carga da VPS chegou a 36.)"

if command -v python3 >/dev/null 2>&1; then
  printf '%s' "${input}" | HOME_DIR="${HOME:-}" MSG_TAIL="${MSG_TAIL}" python3 -I /dev/fd/3 3<<'ONION_TRANSCRIPT_GUARD_PY'
import json, os, re, shlex, sys

try:
    d = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))
except Exception:
    sys.exit(3)
if not isinstance(d, dict):
    sys.exit(3)
TOOL = str(d.get("tool_name") or "")
TI = d.get("tool_input") if isinstance(d.get("tool_input"), dict) else {}
HOME = os.environ.get("HOME_DIR") or os.path.expanduser("~")
CFG = os.environ.get("CLAUDE_CONFIG_DIR") or ""
TAIL = os.environ.get("MSG_TAIL", "")
CWD0 = str(d.get("cwd") or "") or os.getcwd()

PROJ_RE = re.compile(r"(^|/)\.claude[^/]*/projects(/|$)")
CFG_PROJ = os.path.normpath(os.path.join(CFG, "projects")) if CFG else ""
GLOB_RE = re.compile(r"[*?\[]")


def is_proj(p):
    if PROJ_RE.search(p):
        return True
    return bool(CFG_PROJ) and (p == CFG_PROJ or p.startswith(CFG_PROJ + "/"))


def expand(t, assigns, cwd):
    def rep(m):
        name = m.group(1) or m.group(2)
        if name in assigns:
            return assigns[name]
        if name == "HOME":
            return HOME
        if name == "CLAUDE_CONFIG_DIR":
            return CFG or os.path.join(HOME, ".claude")
        return m.group(0)
    t = re.sub(r"\$\{([A-Za-z_][A-Za-z0-9_]*)(?:[:?=+#%/-][^}]*)?\}|\$([A-Za-z_][A-Za-z0-9_]*)", rep, t)
    if t == "~" or t.startswith("~/"):
        t = HOME + t[1:]
    if not t.startswith("/"):
        t = os.path.join(cwd, t)
    return os.path.normpath(t)


MEM_RE = re.compile(r"(^|/)\.claude[^/]*/projects/[^/]+/memory(/|$)")
PARENT_RE = re.compile(r"(^|/)\.claude[^/]*$")


def is_parent(p):
    """Pasta ACIMA de projects que a recursão atravessa: um `.claude*` com projects dentro, ou a HOME com algum."""
    if GLOB_RE.search(p) or not os.path.isdir(p):
        return False
    if PARENT_RE.search(p) and os.path.isdir(os.path.join(p, "projects")):
        return True
    if CFG and os.path.normpath(CFG) == p and os.path.isdir(os.path.join(p, "projects")):
        return True
    if os.path.normpath(HOME) == p:
        try:
            return any(n.startswith(".claude") and os.path.isdir(os.path.join(p, n, "projects")) for n in os.listdir(p))
        except OSError:
            return False
    return False


def classify(tok, assigns, cwd):
    """None = não é transcrito (o arquivo único ou a memória); 'glob', 'dir' ou 'parent' = muitos transcritos."""
    p = expand(tok, assigns, cwd)
    if MEM_RE.search(p):
        return None                                  # a auto memory (.md pequenos) não é transcrito
    if not is_proj(p):
        return "parent" if is_parent(p) else None
    if GLOB_RE.search(p):
        return "glob"
    if os.path.isfile(p) or p.endswith(".jsonl"):
        return None
    return "dir"


# ── pré-passada: tira comentário e corpo de heredoc, extrai $(…) e crase, troca quebra de linha por `;` ──
SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}


def prepass(s):
    out, subs, i, n = [], [], 0, len(s)
    q = None                      # None, "'" ou '"'
    pending = []                  # heredocs abertos nesta linha: (delim, strip_tabs, corpo_e_codigo)
    line_start = 0
    while i < n:
        c = s[i]
        if q == "'":
            out.append(c)
            if c == "'":
                q = None
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            if s[i + 1] == "\n":
                i += 2
                continue
            out.append(s[i:i + 2]); i += 2
            continue
        if c == '"':
            q = None if q == '"' else '"'
            out.append(c); i += 1
            continue
        if c == "$" and s.startswith("$(", i) and not s.startswith("$((", i):
            depth, j, qq = 1, i + 2, None
            while j < n and depth:
                cj = s[j]
                if qq:
                    if cj == qq:
                        qq = None
                elif cj in "'\"":
                    qq = cj
                elif cj == "(":
                    depth += 1
                elif cj == ")":
                    depth -= 1
                j += 1
            subs.append(s[i + 2:j - 1]); out.append(" __ONION_SUBST__ "); i = j
            continue
        if c == "`":
            j = s.find("`", i + 1)
            j = n if j < 0 else j
            subs.append(s[i + 1:j]); out.append(" __ONION_SUBST__ "); i = j + 1
            continue
        if q is None and c == "#" and (i == 0 or s[i - 1] in " \t\n;&|()"):
            while i < n and s[i] != "\n":
                i += 1
            continue
        if q is None and c == "<" and s.startswith("<<", i) and not s.startswith("<<<", i):
            m = re.match(r"<<(-?)\s*(['\"]?)([A-Za-z0-9_.-]+)\2", s[i:])
            if m:
                before = s[line_start:i]
                seg = re.split(r"[;&|(]", before)[-1].split()
                while seg and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", seg[0]) or seg[0] in ("command", "exec", "env", "nice", "nohup", "timeout", "time")):
                    seg = seg[1:]
                is_code = bool(seg) and os.path.basename(seg[0]) in SHELLS
                pending.append((m.group(3), m.group(1) == "-", is_code))
                out.append(" "); i += m.end()
                continue
        if c == "\n" and q is None:
            out.append(" ; "); i += 1; line_start = i
            for delim, strip_tabs, is_code in pending:
                body = []
                while i < n:
                    k = s.find("\n", i)
                    k = n if k < 0 else k
                    ln = s[i:k]; i = k + 1
                    if (ln.lstrip("\t") if strip_tabs else ln) == delim:
                        break
                    body.append(ln)
                if is_code:
                    subs.append("\n".join(body))
            pending = []; line_start = i
            continue
        out.append(c); i += 1
    return "".join(out), subs


SEP = {";", "&", "&&", "|", "||", "(", ")", ";;", "|&", ";&", ";;&"}
REDIR_RE = re.compile(r"^[0-9]*(<|>|>>|<>|>\||&>|&>>|>&|<&|<<<)$")


def segments(text):
    lx = shlex.shlex(text, posix=True, punctuation_chars=True)
    lx.whitespace_split = True
    lx.commenters = ""
    toks = list(lx)
    seg, segs, skip = [], [], False
    for t in toks:
        if skip:
            skip = False
            if t != "(":
                continue
        if REDIR_RE.match(t):
            skip = True
            continue
        if t in SEP or (t and set(t) <= set(";&|()")):
            if seg:
                segs.append(seg)
            seg = []
            continue
        seg.append(t)
    if seg:
        segs.append(seg)
    return segs


ASSIGN_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$", re.S)
WRAP_SIMPLE = {"nohup", "command", "builtin", "exec", "setsid", "time", "sudo", "doas", "stdbuf", "env", "xargs",
               "chrt", "taskset", "ionice", "nice", "flock", "unbuffer", "caffeinate"}
WRAP_ARGOPT = {"-n", "--adjustment", "-u", "-g", "-C", "--chdir", "-c", "--class", "-p", "-I", "-L", "-P",
               "-d", "-a", "-E", "-s", "--max-procs", "--max-args", "-w", "-o"}


def strip_wrappers(w, assigns):
    timed, i = False, 0
    while i < len(w):
        t = w[i]; b = os.path.basename(t)
        m = ASSIGN_RE.match(t)
        if m:
            assigns[m.group(1)] = m.group(2); i += 1
            continue
        if b == "timeout":
            timed = True; i += 1
            while i < len(w) and w[i].startswith("-"):
                i += 2 if w[i] in ("-k", "-s", "--kill-after", "--signal") else 1
            if i < len(w) and re.match(r"^0+(\.0*)?[smhd]?$", w[i]):
                timed = False                        # `timeout 0` DESLIGA o teto
            i += 1                                   # a duração
            continue
        if b in WRAP_SIMPLE:
            i += 1
            while i < len(w) and (w[i].startswith("-") or (b == "env" and ASSIGN_RE.match(w[i]))):
                if b == "env" and ASSIGN_RE.match(w[i]):
                    i += 1; continue
                takes = (w[i] in ("-u", "-g", "-C")) if b == "sudo" else (w[i] in WRAP_ARGOPT)
                i += 2 if takes else 1
            if b in ("chrt", "taskset", "flock") and i < len(w):
                i += 1                               # prioridade, máscara ou arquivo de trava
            continue
        break
    return w[i:], timed


SEARCH = {"grep", "egrep", "fgrep", "rgrep", "rg", "ugrep", "ug", "ag"}
SHORT_ARG = {"grep": set("efmABCdDX"), "egrep": set("efmABCdDX"), "fgrep": set("efmABCdDX"), "rgrep": set("efmABCdDX"),
             "rg": set("efmABCgtTjrEMd"), "ugrep": set("efmABCdDgtOMKNJ"), "ug": set("efmABCdDgtOMKNJ"),
             "ag": set("ABCGgm")}
LONG_ARG = {"--regexp", "--file", "--max-count", "--after-context", "--before-context", "--context", "--directories",
            "--devices", "--include", "--exclude", "--exclude-dir", "--exclude-from", "--label", "--glob", "--iglob",
            "--type", "--type-not", "--threads", "--max-depth", "--maxdepth", "--max-filesize", "--sort", "--sortr",
            "--type-add", "--replace", "--encoding", "--pre", "--pre-glob", "--ignore-file", "--file-type",
            "--file-extension", "--include-dir", "--include-from", "--format", "--depth"}


def judge_search(b, args, assigns, cwd):
    """Devolve a lista de alvos de transcrito (tipo, token) que a busca varreria em massa."""
    recursive = b in ("rg", "ugrep", "ug", "ag", "rgrep")
    has_pat_opt, pos, k = False, [], 0
    files_mode = False
    while k < len(args):
        a = args[k]
        if a == "--":
            pos.extend(args[k + 1:]); break
        if a.startswith("--"):
            name, eq, val = a.partition("=")
            if name in ("--recursive", "--dereference-recursive") or (name == "--directories" and (val if eq else (args[k + 1] if k + 1 < len(args) else "")) == "recurse"):
                recursive = True
            if name in ("--regexp", "--file"):
                has_pat_opt = True
            if name == "--files":
                files_mode = True
            k += 1 if eq or name not in LONG_ARG else 2
            continue
        if a.startswith("-") and len(a) > 1:
            j = 1
            while j < len(a):
                ch = a[j]
                if ch in SHORT_ARG.get(b, set()):
                    if ch in "ef":
                        has_pat_opt = True
                    val = a[j + 1:] if j + 1 < len(a) else (args[k + 1] if k + 1 < len(args) else "")
                    if ch == "d" and b in ("grep", "egrep", "fgrep", "ugrep", "ug") and val == "recurse":
                        recursive = True
                    if j + 1 >= len(a):
                        k += 1                       # o argumento é a próxima palavra
                    break
                if ch in "rR" and b != "rg":
                    recursive = True
                j += 1
            k += 1
            continue
        pos.append(a); k += 1
    if files_mode:
        return []
    targets = pos if has_pat_opt else pos[1:]
    if not targets and recursive:
        targets = ["."]
    # rg/ag/ugrep NÃO entram em pasta oculta sem --hidden (medido na re-revisão do #1896): da HOME eles nem chegam
    # ao .claude*; a pasta-pai `.claude*` dada como alvo é outra coisa (projects dentro dela não é oculta)
    hidden = any(a == "--hidden" or a.startswith("--unrestricted") or (a.startswith("-") and not a.startswith("--")
                 and ("." in a[1:] or "uu" in a[1:])) for a in args)
    hits = []
    for t in targets:
        c = classify(t, assigns, cwd)
        if c == "parent" and b in ("rg", "ag", "ugrep", "ug") and not hidden \
                and not PARENT_RE.search(expand(t, assigns, cwd)):
            continue
        if c == "glob" or (c in ("dir", "parent") and recursive):
            hits.append((c, t))
    return hits


def judge(text, timed_outer, depth, state):
    if depth > 8:
        return []
    clean, subs = prepass(text)
    hits = []
    for s in subs:
        hits += judge(s, False, depth + 1, state)
    for w in segments(clean):
        if all(ASSIGN_RE.match(x) for x in w):
            for x in w:
                m = ASSIGN_RE.match(x); state["assigns"][m.group(1)] = m.group(2)
            continue
        if w and w[0] in ("export", "declare", "local", "readonly", "typeset"):
            for x in w[1:]:
                m = ASSIGN_RE.match(x)
                if m:
                    state["assigns"][m.group(1)] = m.group(2)
            continue
        rest, timed = strip_wrappers(list(w), state["assigns"])
        timed = timed or timed_outer
        if not rest:
            continue
        b = os.path.basename(rest[0])
        if b in ("cd", "pushd") and len(rest) >= 2:
            state["cwd"] = expand(rest[1], state["assigns"], state["cwd"])
            continue
        if b in SHELLS:
            for k, a in enumerate(rest[1:], 1):
                if a.startswith("-") and not a.startswith("--") and "c" in a[1:] and k + 1 < len(rest):
                    hits += judge(rest[k + 1], timed, depth + 1, state)
                    break
            continue
        if b == "eval":
            hits += judge(" ".join(rest[1:]), timed, depth + 1, state)
            continue
        if b in SEARCH and not timed:
            hits += [(b, c, t) for c, t in judge_search(b, rest[1:], state["assigns"], state["cwd"])]
            continue
        if b == "find" and not timed:
            roots = []
            for a in rest[1:]:
                if a.startswith("-") or a in ("(", "!", "\\("):
                    break
                roots.append(a)
            if not roots:
                roots = ["."]
            ex = [k for k, a in enumerate(rest) if a in ("-exec", "-execdir", "-ok", "-okdir")]
            if any(k + 1 < len(rest) and os.path.basename(rest[k + 1]) in SEARCH for k in ex):
                for r in roots:
                    c = classify(r, state["assigns"], state["cwd"])
                    if c:
                        hits.append(("find -exec", c, r))
    return hits


def main():
    if TOOL == "Grep":
        p = str(TI.get("path") or "") or CWD0
        if classify(p, {}, CWD0) in ("dir", "glob", "parent"):
            sys.stderr.write("GUARDA-PRETOOLUSE (busca em transcritos): a ferramenta Grep sobre a pasta de transcritos "
                             f"`{p}` foi negada — ela varre todos os transcritos e não aceita teto de tempo. Use o Bash. " + TAIL + "\n")
            return 2
        return 0
    cmd = TI.get("command")
    if not isinstance(cmd, str) or not cmd.strip():
        return 0
    state = {"assigns": {}, "cwd": os.path.normpath(CWD0)}
    try:
        hits = judge(cmd, False, 0, state)
    except ValueError:
        return 3                                     # aspas desbalanceadas: o bash julga pela forma
    if not hits:
        return 0
    b, c, t = hits[0]
    what = "um glob de transcritos" if c == "glob" else "a pasta de transcritos"
    sys.stderr.write(f"GUARDA-PRETOOLUSE (busca em transcritos): `{b}` sobre {what} `{t}` sem `timeout` foi negado — "
                     "busca em massa sem teto de tempo sobre ~/.claude*/projects. " + TAIL + "\n")
    return 2


sys.exit(main())
ONION_TRANSCRIPT_GUARD_PY
  rc=$?
  case "${rc}" in
    0) exit 0 ;;
    2) exit 2 ;;
  esac
fi
# ── modo degradado (sem python3, JSON ilegível ou aspas desbalanceadas): fecha só pela FORMA do texto cru ──
flat=$(printf '%s' "${input}" | tr -d "\"'\\\\")
if grep -qE '(^|[^[:alnum:]_-])(grep|egrep|fgrep|rg|ugrep|ug|ag)([[:space:]]|$)|tool_name:[[:space:]]*Grep' <<< "${flat}" \
   && grep -qE '\.claude[^/[:space:]]*/projects(/|[[:space:],}]|$)' <<< "${flat}" \
   && ! grep -qE '(^|[^[:alnum:]_-])timeout[[:space:]]' <<< "${flat}" \
   && ! grep -qE '\.claude[^/[:space:]]*/projects/[^*?[:space:]]+\.jsonl([[:space:],}]|$)' <<< "${flat}"; then
  echo "GUARDA-PRETOOLUSE (busca em transcritos): busca sobre ~/.claude*/projects sem \`timeout\` negada (a análise não rodou: python3 ausente ou entrada ilegível; fechado pela forma). ${MSG_TAIL}" >&2
  exit 2
fi
exit 0
