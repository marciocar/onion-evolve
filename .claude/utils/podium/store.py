"""Armazenamento do Pódio em SQLite (podium.db, modo WAL).

A sessão inteira vive em `data_json`; as colunas soltas existem para consulta e ordenação.
`commit_batch` grava sessões, eventos e offset numa transação só: reprocessar o spool depois de
uma queda é idempotente.
"""
from __future__ import annotations

import json
import sqlite3
import threading
import time
from pathlib import Path

DB_NAME = "podium.db"
SCHEMA_VERSION = 1
EVENT_RETENTION_S = 7 * 24 * 3600

SCHEMA = """
CREATE TABLE IF NOT EXISTS sessions (
    session_id   TEXT PRIMARY KEY,
    slot         TEXT,
    state        TEXT NOT NULL,
    state_since  REAL,
    readonly     INTEGER NOT NULL DEFAULT 1,
    last_event_ts REAL,
    data_json    TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_state ON sessions(state, state_since);
CREATE INDEX IF NOT EXISTS sessions_slot ON sessions(slot);
CREATE TABLE IF NOT EXISTS events (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    session_id   TEXT,
    event        TEXT NOT NULL,
    ts           REAL NOT NULL,
    payload_json TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS events_session ON events(session_id, ts);
CREATE TABLE IF NOT EXISTS offsets (
    name   TEXT PRIMARY KEY,
    offset INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS pending (
    request_id   TEXT PRIMARY KEY,
    session_id   TEXT NOT NULL,
    kind         TEXT NOT NULL,
    tool_use_id  TEXT,
    payload_json TEXT NOT NULL,
    created_ts   REAL NOT NULL,
    resolved_ts  REAL,
    decision     TEXT
);
"""


class Store:
    def __init__(self, state_dir: Path):
        self.path = Path(state_dir) / DB_NAME
        self._lock = threading.RLock()
        self._db = sqlite3.connect(self.path, check_same_thread=False, isolation_level=None)
        self._db.row_factory = sqlite3.Row
        self._db.execute("PRAGMA journal_mode=WAL")
        self._db.execute("PRAGMA busy_timeout=5000")
        self._migrate()

    def _migrate(self) -> None:
        with self._lock:
            ver = self._db.execute("PRAGMA user_version").fetchone()[0]
            if ver < 1:
                self._db.executescript(SCHEMA)
                self._db.execute(f"PRAGMA user_version={SCHEMA_VERSION}")

    def close(self) -> None:
        with self._lock:
            self._db.close()

    # --- leitura -------------------------------------------------------------------------------
    def get_session(self, session_id: str) -> dict | None:
        with self._lock:
            row = self._db.execute("SELECT data_json FROM sessions WHERE session_id=?", (session_id,)).fetchone()
        return json.loads(row[0]) if row else None

    def list_sessions(self) -> list[dict]:
        with self._lock:
            rows = self._db.execute("SELECT data_json FROM sessions ORDER BY state_since").fetchall()
        return [json.loads(r[0]) for r in rows]

    def sessions_with_slot(self, slot: str) -> list[dict]:
        with self._lock:
            rows = self._db.execute("SELECT data_json FROM sessions WHERE slot=?", (slot,)).fetchall()
        return [json.loads(r[0]) for r in rows]

    def get_offset(self, name: str) -> int:
        with self._lock:
            row = self._db.execute("SELECT offset FROM offsets WHERE name=?", (name,)).fetchone()
        return int(row[0]) if row else 0

    def events_for(self, session_id: str, limit: int = 200) -> list[dict]:
        with self._lock:
            rows = self._db.execute(
                "SELECT event, ts, payload_json FROM events WHERE session_id=? ORDER BY ts DESC LIMIT ?",
                (session_id, limit)).fetchall()
        return [{"event": r[0], "ts": r[1], "data": json.loads(r[2])} for r in rows]

    # --- escrita -------------------------------------------------------------------------------
    def _put_session(self, s: dict) -> None:
        self._db.execute(
            "INSERT INTO sessions(session_id, slot, state, state_since, readonly, last_event_ts, data_json) "
            "VALUES(?,?,?,?,?,?,?) ON CONFLICT(session_id) DO UPDATE SET slot=excluded.slot, "
            "state=excluded.state, state_since=excluded.state_since, readonly=excluded.readonly, "
            "last_event_ts=excluded.last_event_ts, data_json=excluded.data_json",
            (s["session_id"], s.get("slot"), s["state"], s.get("state_since"), int(bool(s.get("readonly"))),
             s.get("last_event_ts"), json.dumps(s, ensure_ascii=False)))

    def put_session(self, s: dict) -> None:
        with self._lock:
            self._put_session(s)

    def commit_batch(self, sessions: list[dict], events: list[dict], offsets: dict[str, int]) -> None:
        with self._lock:
            self._db.execute("BEGIN IMMEDIATE")
            try:
                for s in sessions:
                    self._put_session(s)
                for e in events:
                    self._db.execute(
                        "INSERT INTO events(session_id, event, ts, payload_json) VALUES(?,?,?,?)",
                        (e.get("session_id"), e["event"], e["ts"], json.dumps(e.get("data") or {}, ensure_ascii=False)))
                for name, off in offsets.items():
                    self._db.execute(
                        "INSERT INTO offsets(name, offset) VALUES(?,?) ON CONFLICT(name) DO UPDATE SET offset=excluded.offset",
                        (name, int(off)))
                self._db.execute("COMMIT")
            except BaseException:
                self._db.execute("ROLLBACK")
                raise

    def prune_events(self, now: float | None = None) -> int:
        cutoff = (now or time.time()) - EVENT_RETENTION_S
        with self._lock:
            cur = self._db.execute("DELETE FROM events WHERE ts < ?", (cutoff,))
        return cur.rowcount
