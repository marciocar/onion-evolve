"""Leitura do worklog do Onion (`<repo>/.claude/sessions/<slug>/`) para o cartão.

Formatos medidos num repositório adotante (2026-11-26): `context.md` com título, `Task:`/`Branch:`/`Worktree:`;
id do ClickUp em URL, em `Task: <id>`, em `**Task ID**: <id>` ou em `task-id.txt`; `plan.md` com
checklist `[x]/[~]/[ ]` ou fases `[ACTIVE]`. Nenhum `STATE.md`.
"""
from __future__ import annotations

import re
from pathlib import Path

CLICKUP_URL_RE = re.compile(r"app\.clickup\.com/t/([A-Za-z0-9]+)")
# Formas medidas: "Task: <id>", "**Task ID**: <id>", "Task ClickUp: <id>", "ClickUp: <id>".
CLICKUP_LABEL_RE = re.compile(
    r"\*{0,2}(?:Task(?: ID| ClickUp)?|ClickUp)\*{0,2}\s*:\s*\*{0,2}\s*\[?`?([A-Za-z0-9]{7,12})\b")
FIELD_RE = {
    "worktree": re.compile(r"Worktree\*{0,2}\s*:\s*\*{0,2}\s*`?([^\s`·|]+)"),
    "branch": re.compile(r"Branch\*{0,2}\s*:\s*\*{0,2}\s*`?([^\s`·|]+)"),
}
# Forma solta medida: "Worktree: /x · branch feature/y (de origin/master …)".
BRANCH_LOOSE_RE = re.compile(r"\bbranch\s+`?((?:feature|fix|hotfix|bugfix|release|chore|feat)/[\w./-]+)")
CHECK_RE = re.compile(r"^\s*[-*]\s*\[([ xX~])\]\s*(.+?)\s*$", re.M)
ACTIVE_HEADING_RE = re.compile(r"^#{2,4}\s*(.+?)\s*\[ACTIVE\](.*)$", re.M)
MAX_READ = 512 * 1024


def _read(path: Path) -> str | None:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read(MAX_READ)
    except OSError:
        return None


# Reserva: id no meio da frase ("ClickUp: épico `wdqp10kg3c`", "Task pai wdqp10prb2", "Task: [x] … (wdqp10m1gt)").
ID_TOKEN_RE = re.compile(r"(?<![\w/.-])(?=[a-z0-9]*\d)(?=[a-z0-9]*[a-z])([a-z0-9]{7,12})(?![\w/-])(?!\.\w)")
TASK_LINE_RE = re.compile(r"(?i)clickup|\btask\b")
NO_TASK_RE = re.compile(r"(?i)ainda não existe|a criar|não foi criad|sem task")
HEAD_LINES = 40


def plausible_id(tok: str) -> bool:
    """Id do ClickUp mistura letras e números; hexadecimal puro é quase sempre hash de commit."""
    if not re.search(r"\d", tok) or not re.search(r"[a-z]", tok) or tok != tok.lower():
        return False
    return not (re.fullmatch(r"[0-9a-f]+", tok) and not tok.startswith("86"))


def _id_in_task_lines(text: str) -> str | None:
    lines = []
    for ln in text.splitlines()[:HEAD_LINES]:
        if not TASK_LINE_RE.search(ln):
            continue
        cut = NO_TASK_RE.search(ln)
        lines.append(ln[: cut.start()] if cut else ln)  # depois de "a criar"/"ainda não existe", nada vale
    lines.sort(key=lambda ln: 0 if "clickup" in ln.lower() else 1)  # linhas de ClickUp primeiro
    for ln in lines:
        for m in ID_TOKEN_RE.finditer(ln):
            if plausible_id(m.group(1)):
                return m.group(1)
    return None


def clickup_id(context_text: str | None, task_id_txt: str | None) -> str | None:
    if context_text:
        m = CLICKUP_URL_RE.search(context_text)
        if m:
            return m.group(1)
        for m in CLICKUP_LABEL_RE.finditer(context_text):
            if plausible_id(m.group(1)):
                return m.group(1)
        loose = _id_in_task_lines(context_text)
        if loose:
            return loose
    if task_id_txt and task_id_txt.split():
        token = task_id_txt.split()[0]
        if re.fullmatch(r"[A-Za-z0-9]{7,12}", token) and plausible_id(token.lower()):
            return token
    return None


def current_item(plan_text: str | None) -> dict | None:
    if not plan_text:
        return None
    checks = CHECK_RE.findall(plan_text)
    done = sum(1 for mark, _ in checks if mark in "xX")
    pick = next((txt for mark, txt in checks if mark == "~"), None) or next((txt for mark, txt in checks if mark == " "), None)
    if pick is None:
        m = ACTIVE_HEADING_RE.search(plan_text)
        if m:
            pick = (m.group(1) + m.group(2)).strip(" —-")
    if pick is None and not checks:
        return None
    return {"text": pick, "done": done, "total": len(checks)}


def read(repo: Path, slug: str) -> dict | None:
    base = Path(repo) / ".claude" / "sessions" / slug
    if not base.is_dir():
        return None
    ctx = _read(base / "context.md")
    out = {"slug": slug, "title": None, "worktree": None, "branch": None, "clickup": None, "current": None}
    if ctx:
        m = re.search(r"^#\s+(.+?)\s*$", ctx, re.M)
        out["title"] = m.group(1) if m else None
        for key, rx in FIELD_RE.items():
            m = rx.search(ctx)
            if m:
                out[key] = m.group(1).rstrip(".,;)")
        if not out["branch"]:
            m = BRANCH_LOOSE_RE.search(ctx)
            out["branch"] = m.group(1).rstrip(".,;)") if m else None
    cid = clickup_id(ctx, _read(base / "task-id.txt"))
    if cid:
        out["clickup"] = {"id": cid, "url": f"https://app.clickup.com/t/{cid}"}
    out["current"] = current_item(_read(base / "plan.md"))
    return out
