"""Leitura incremental do transcript JSONL do Claude Code (até 170 MB medidos).

Primeira leitura: cabeça (1º pedido humano) + cauda com teto, ampliada se o último pedido humano
não estiver nela, + busca reversa por marcadores raros (título, PR) que podem ter ficado longe.
Depois: só os bytes novos. Tudo o que sai daqui é dado não confiável (R15.2): quem renderiza escapa.
"""
from __future__ import annotations

import json
import os
import re
from datetime import datetime
from pathlib import Path

TAIL_BYTES = 8 * 1024 * 1024
TAIL_MAX_BYTES = 32 * 1024 * 1024
HEAD_MAX_BYTES = 4 * 1024 * 1024
MARKER_CHUNK = 4 * 1024 * 1024

HUMAN_SKIP_PREFIXES = ("<command-", "<local-command", "<task-notification", "<system-reminder",
                       "Caveat:", "<bash-", "<agent-message",
                       "[Request interrupted")  # marca do Claude Code ao interromper; não é pedido do maestro
RECAP_SUFFIX = re.compile(r"\s*\((?:disable|turn off) recaps in /config\)\s*$")
WORKLOG_RE = re.compile(r"\.claude/sessions/([A-Za-z0-9][A-Za-z0-9._-]*)/")
EDIT_TOOLS = ("Edit", "Write", "MultiEdit", "NotebookEdit")
MAX_COMMANDS = 12
MAX_FILES = 50
MAX_PRS = 3
MAX_TURN_TEXTS = 20
MAX_TURN_CHARS = 60_000
BG_ID_RE = re.compile(r"(?:running in background with ID|agentId)\W+([A-Za-z0-9_-]{6,40})")
NOTIFY_RE = re.compile(r"<task-notification>(.*?)</task-notification>", re.S)
TASK_ID_RE = re.compile(r"<task-id>([A-Za-z0-9_-]+)</task-id>")
STATUS_RE = re.compile(r"<status>(\w+)</status>")
DONE_STATUSES = {"completed", "failed", "stopped", "killed", "error", "cancelled", "canceled"}


def _row_text(row: dict) -> str:
    """Todo texto de uma linha (conteúdo do usuário, resultados de ferramenta, fila de mensagens)."""
    parts = []
    if isinstance(row.get("content"), str):
        parts.append(row["content"])
    c = (row.get("message") or {}).get("content")
    if isinstance(c, str):
        parts.append(c)
    elif isinstance(c, list):
        for b in c:
            if not isinstance(b, dict):
                continue
            if isinstance(b.get("text"), str):
                parts.append(b["text"])
            inner = b.get("content")
            if isinstance(inner, str):
                parts.append(inner)
            elif isinstance(inner, list):
                parts.extend(x.get("text", "") for x in inner if isinstance(x, dict))
    return "\n".join(parts)


def parse_ts(value) -> float | None:
    if not value or not isinstance(value, str):
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


COMMAND_NAME_RE = re.compile(r"<command-name>\s*(/?[^<\s]+)\s*</command-name>")
COMMAND_ARGS_RE = re.compile(r"<command-args>(.*?)</command-args>", re.S)
BASH_INPUT_RE = re.compile(r"^\s*<bash-input>(.*?)</bash-input>", re.S)


def human_text(row: dict) -> str | None:
    """Texto de um pedido do maestro, ou None se a linha não for um pedido humano."""
    if row.get("type") != "user" or row.get("isMeta") or row.get("isSidechain") or row.get("isCompactSummary"):
        return None
    content = (row.get("message") or {}).get("content")
    if isinstance(content, list):
        if any(isinstance(b, dict) and b.get("type") == "tool_result" for b in content):
            return None
        content = "\n".join(b.get("text", "") for b in content if isinstance(b, dict) and b.get("type") == "text")
    if not isinstance(content, str) or not content.strip():
        return None
    # Comando com "/" digitado pelo maestro (medido: <command-message>…<command-name>/x</command-name><command-args>…).
    cm = COMMAND_NAME_RE.search(content)
    if cm and content.lstrip().startswith(("<command-message>", "<command-name>")):
        name = cm.group(1) if cm.group(1).startswith("/") else "/" + cm.group(1)
        am = COMMAND_ARGS_RE.search(content)
        args = (am.group(1).strip() if am else "")
        return f"{name} {args}".strip()
    # Linha com "!" (modo bash): o Claude Code grava <bash-input>cmd</bash-input> e não dispara o
    # UserPromptSubmit (medido em 2026-11-27, os merges da Natacha). É pedido do maestro: mostra como "! cmd".
    bm = BASH_INPUT_RE.match(content)
    if bm:
        return "! " + bm.group(1).strip()
    if content.lstrip().startswith(HUMAN_SKIP_PREFIXES):
        return None
    return content


class Digest:
    """O que o cartão precisa, acumulado linha a linha em ordem."""

    def __init__(self):
        self.title = None
        self.prs: list[dict] = []   # PRs citados, do mais recente ao mais antigo (no máx. MAX_PRS)
        self.permission_mode = None
        self.recap = None            # {"text", "ts"}
        self.first_prompt = None     # {"text", "ts"}
        self.last_prompt = None      # {"text", "ts"}
        self.last_answer = None      # {"text", "ts"}
        self.prev_prompt = None      # o turno anterior, que "sobe" quando chega um pedido novo
        self.prev_answer = None
        self.turn_texts: list[dict] = []  # tudo o que a sessão escreveu no turno, em ordem
        self.turn_tools: dict[str, int] = {}
        self.turn_files: list[str] = []
        self.turn_commands: list[str] = []
        self.todos = None
        self.worklogs: dict[str, int] = {}   # slug → ordem do último toque
        self.compactions = 0
        self._seq = 0
        # Só para sessões descobertas (sem hook): "idle" quando o turno terminou, "working" quando há
        # pedido ou ferramenta em andamento. Medido: o fim de turno grava system/turn_duration.
        self.phase = None
        self.phase_ts = None
        # Tarefas em segundo plano (Bash/Agent com run_in_background): começam no tool_result
        # ("running in background with ID: X") e terminam na <task-notification> com status final.
        self.background: dict[str, dict] = {}
        self._bg_pending: dict[str, dict] = {}   # tool_use_id → descrição, até o id da tarefa chegar

    def _track_background(self, row: dict) -> None:
        text = _row_text(row)
        if not text:
            return
        if "<task-notification>" in text:
            for block in NOTIFY_RE.findall(text):
                tid, status = TASK_ID_RE.search(block), STATUS_RE.search(block)
                if tid and status and status.group(1).lower() in DONE_STATUSES:
                    self.background.pop(tid.group(1), None)
        c = (row.get("message") or {}).get("content")
        if row.get("type") == "user" and isinstance(c, list):
            for b in c:
                if isinstance(b, dict) and b.get("type") == "tool_result" and b.get("tool_use_id") in self._bg_pending:
                    m = BG_ID_RE.search(_row_text({"message": {"content": [b]}}))
                    info = self._bg_pending.pop(b["tool_use_id"])
                    if m:
                        self.background[m.group(1)] = info

    def feed(self, row: dict) -> None:
        self._seq += 1
        self._track_background(row)
        t = row.get("type")
        if t == "ai-title" and row.get("aiTitle"):
            self.title = row["aiTitle"]
        elif t == "pr-link" and row.get("prUrl"):
            # O pr-link se repete a cada PR citado (dezenas por sessão, medido): não é "o PR da sessão".
            pr = {"number": row.get("prNumber"), "url": row["prUrl"]}
            self.prs = [pr] + [p for p in self.prs if p["url"] != pr["url"]]
            self.prs = self.prs[:MAX_PRS]
        elif t == "permission-mode" and row.get("permissionMode"):
            self.permission_mode = row["permissionMode"]
        elif t == "system":
            sub = row.get("subtype")
            if sub == "away_summary" and row.get("content"):
                self.recap = {"text": RECAP_SUFFIX.sub("", row["content"]).strip(), "ts": parse_ts(row.get("timestamp"))}
            elif sub == "compact_boundary":
                self.compactions += 1
            elif sub == "turn_duration":
                self.phase, self.phase_ts = "idle", parse_ts(row.get("timestamp"))
        text = human_text(row)
        if text is not None:
            item = {"text": text, "ts": parse_ts(row.get("timestamp"))}
            if self.first_prompt is None:
                self.first_prompt = item
            if self.last_prompt is not None:
                self.prev_prompt, self.prev_answer = self.last_prompt, self.last_answer
            self.last_prompt = item
            self.phase, self.phase_ts = "working", item["ts"]
            self.last_answer = None
            self.turn_texts = []
            self.turn_tools, self.turn_files, self.turn_commands = {}, [], []
            return
        if t == "assistant" and not row.get("isSidechain"):
            self._feed_assistant(row)

    def _feed_assistant(self, row: dict) -> None:
        blocks = (row.get("message") or {}).get("content") or []
        if not isinstance(blocks, list):
            return
        for b in blocks:
            if not isinstance(b, dict):
                continue
            if b.get("type") == "text" and (b.get("text") or "").strip():
                self.last_answer = {"text": b["text"], "ts": parse_ts(row.get("timestamp"))}
                # Medido (2026-11-28): o relatório do turno vinha num texto anterior e a frase final só
                # dizia "confirme A, B, C e D". O cartão precisa do turno inteiro.
                self.turn_texts.append(self.last_answer)
                while len(self.turn_texts) > MAX_TURN_TEXTS or (
                        len(self.turn_texts) > 1 and sum(len(x["text"]) for x in self.turn_texts) > MAX_TURN_CHARS):
                    self.turn_texts.pop(0)
            elif b.get("type") == "tool_use":
                name = b.get("name") or "?"
                inp = b.get("input") if isinstance(b.get("input"), dict) else {}
                self.turn_tools[name] = self.turn_tools.get(name, 0) + 1
                if inp.get("run_in_background") and b.get("id"):
                    from state import tool_summary
                    self._bg_pending[b["id"]] = {"name": name, "summary": tool_summary(name, inp),
                                                  "since": parse_ts(row.get("timestamp"))}
                fp = inp.get("file_path") or inp.get("notebook_path")
                if name in EDIT_TOOLS and isinstance(fp, str) and fp not in self.turn_files:
                    self.turn_files.append(fp)
                    self.turn_files = self.turn_files[-MAX_FILES:]
                if name == "Bash" and isinstance(inp.get("command"), str):
                    first = inp["command"].strip().splitlines()[0] if inp["command"].strip() else ""
                    self.turn_commands.append(first[:120])
                    self.turn_commands = self.turn_commands[-MAX_COMMANDS:]
                if name == "TodoWrite" and isinstance(inp.get("todos"), list):
                    self.todos = [{"content": str(x.get("content", ""))[:200], "status": x.get("status")}
                                  for x in inp["todos"] if isinstance(x, dict)]
                try:
                    blob = json.dumps(inp, ensure_ascii=False)
                except (TypeError, ValueError):
                    blob = ""
                for m in WORKLOG_RE.finditer(blob):
                    if not m.group(1).startswith("_"):
                        self.worklogs[m.group(1)] = self._seq

    def recap_is_fresh(self) -> bool:
        if not self.recap or self.recap.get("ts") is None:
            return False
        if not self.last_prompt or self.last_prompt.get("ts") is None:
            return True
        return self.recap["ts"] > self.last_prompt["ts"]

    def latest_worklog(self) -> str | None:
        return max(self.worklogs, key=self.worklogs.get) if self.worklogs else None


def _parse_lines(data: bytes) -> list[dict]:
    rows = []
    for raw in data.split(b"\n"):
        if not raw.strip():
            continue
        try:
            obj = json.loads(raw)
        except ValueError:
            continue
        if isinstance(obj, dict):
            rows.append(obj)
    return rows


def _read_range(path: Path, start: int, end: int) -> bytes:
    with open(path, "rb") as f:
        f.seek(start)
        return f.read(end - start)


def _complete_lines(data: bytes, drop_first_partial: bool) -> bytes:
    if drop_first_partial:
        nl = data.find(b"\n")
        data = data[nl + 1:] if nl >= 0 else b""
    end = data.rfind(b"\n")
    return data[: end + 1] if end >= 0 else b""


def _last_line_with(path: Path, size: int, marker: bytes, stop_at: int) -> dict | None:
    """Busca reversa, em blocos, pela última linha que contém `marker` antes de `stop_at`."""
    pos = stop_at
    carry = b""
    with open(path, "rb") as f:
        while pos > 0:
            start = max(0, pos - MARKER_CHUNK)
            f.seek(start)
            chunk = f.read(pos - start) + carry
            idx = chunk.rfind(marker)
            while idx >= 0:
                ls = chunk.rfind(b"\n", 0, idx) + 1
                le = chunk.find(b"\n", idx)
                if (ls > 0 or start == 0) and le >= 0:
                    try:
                        obj = json.loads(chunk[ls:le])
                        if isinstance(obj, dict):
                            return obj
                    except ValueError:
                        pass
                idx = chunk.rfind(marker, 0, idx)
            nl = chunk.find(b"\n")
            carry = chunk[: nl] if nl >= 0 and start > 0 else b""
            pos = start
    return None


HISTORY_TAIL_BYTES = 16 * 1024 * 1024


def history(path, n: int = 5) -> list[dict]:
    """Os últimos `n` turnos (pedido do maestro + última resposta de texto), do mais antigo ao mais novo.

    Lê só a cauda (até 16 MB): turnos mais antigos que isso ficam de fora, e a lista diz quantos achou."""
    path = Path(path)
    try:
        size = path.stat().st_size
    except OSError:
        return []
    start = max(0, size - HISTORY_TAIL_BYTES)
    rows = _parse_lines(_complete_lines(_read_range(path, start, size), drop_first_partial=start > 0))
    turns: list[dict] = []
    for row in rows:
        text = human_text(row)
        if text is not None:
            turns.append({"prompt": text, "prompt_ts": parse_ts(row.get("timestamp")), "answer": None, "answer_ts": None})
            continue
        if turns and row.get("type") == "assistant" and not row.get("isSidechain"):
            for b in (row.get("message") or {}).get("content") or []:
                if isinstance(b, dict) and b.get("type") == "text" and (b.get("text") or "").strip():
                    turns[-1]["answer"] = b["text"]
                    turns[-1]["answer_ts"] = parse_ts(row.get("timestamp"))
    return turns[-n:] if n > 0 else []


class TranscriptReader:
    def __init__(self, path):
        self.path = Path(path)
        self.offset = 0
        self.digest = Digest()
        self.loaded = False
        self.size = 0

    def refresh(self) -> bool:
        """Lê o que for novo. Devolve True se algo mudou."""
        try:
            size = self.path.stat().st_size
        except OSError:
            return False
        if not self.loaded or size < self.offset:
            self._initial(size)
            return True
        if size == self.offset:
            return False
        data = _complete_lines(_read_range(self.path, self.offset, size), drop_first_partial=False)
        if not data:
            return False
        for row in _parse_lines(data):
            self.digest.feed(row)
        self.offset += len(data)
        self.size = size
        return True

    def _initial(self, size: int) -> None:
        d = Digest()
        head = self._head_first_prompt(size)
        tail_len = min(size, TAIL_BYTES)
        while True:
            start = size - tail_len
            raw = _read_range(self.path, start, size)
            data = _complete_lines(raw, drop_first_partial=start > 0)
            rows = _parse_lines(data)
            if any(human_text(r) is not None for r in rows) or tail_len >= min(size, TAIL_MAX_BYTES):
                break
            tail_len = min(size, tail_len * 2, TAIL_MAX_BYTES)
        tail_start = size - tail_len
        # Marcadores raros que podem estar antes da cauda.
        if tail_start > 0:
            for marker in (b'"type":"ai-title"', b'"type":"pr-link"', b'"type":"permission-mode"'):
                if not any(r.get("type") == marker.split(b'"')[-2].decode() for r in rows):
                    row = _last_line_with(self.path, size, marker, tail_start)
                    if row:
                        d.feed(row)
        if head is not None:
            d.first_prompt = head
        for row in rows:
            d.feed(row)
        if head is not None:
            d.first_prompt = head
        self.digest = d
        # Fim absoluto da última linha completa (a linha cortada no início da cauda não conta).
        last_nl = raw.rfind(b"\n") if tail_len else -1
        self.offset = start + last_nl + 1 if last_nl >= 0 else start
        self.size = size
        self.loaded = True

    def _head_first_prompt(self, size: int):
        n = 0
        with open(self.path, "rb") as f:
            for raw in f:
                n += len(raw)
                if n > HEAD_MAX_BYTES:
                    return None
                try:
                    row = json.loads(raw)
                except ValueError:
                    continue
                if isinstance(row, dict):
                    text = human_text(row)
                    if text is not None:
                        return {"text": text, "ts": parse_ts(row.get("timestamp"))}
        return None
