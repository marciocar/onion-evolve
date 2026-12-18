#!/usr/bin/env python3
"""rerank-p95: the daily evaluator of onion-vps-rerank for the local alarms contract.

Contract: onion-vps-vaultwarden docs/alarms/README.md (SAC-894). One pair per source in the alarm dir
(~/.local/state/onion/alarms/): <source>.json only on failure (one line, keys source, ts, rc, stage, cure) and
<source>.last-ok (one UTC ISO line) on success, which deletes the .json at the same time. Atomic writes (dot temp in
the same dir, then rename), mode 600. No secret, host, IP or e-mail.

Run by cron of the alarm dir owner at 00:10 UTC (design rerank-design-1217 §5). It reads requests-<UTC yesterday>.jsonl
from the server log and computes the nearest-rank p95 over every total_ms (deadline and busy included). Stages:
  down  `systemctl is-active onion-vps-rerank` is not `active`              rc 3
  log   the day file is unreadable, or a line is out of format             rc 2
        (exactly ts, id, outcome, n_cand, queue_ms, total_ms: a line with any other key, e.g. the question, fails)
  p95   p95 > 3000 ms                                                       rc 1
Otherwise it writes .last-ok, also on a day without traffic (no file): the dead man is the evaluator's, not traffic's.
Exit: 0 ok · 1 alarm written · 2 could not write the alarm.
"""
import argparse
import datetime
import json
import math
import os
import pathlib
import subprocess
import sys
import tempfile

SOURCE = "rerank-p95"
UNIT = "onion-vps-rerank"
LIMIT_MS = 3000
KEYS = {"ts", "id", "outcome", "n_cand", "queue_ms", "total_ms"}
OUTCOMES = {"ok", "busy", "deadline", "bad_request", "too_large", "internal", "version"}
DIAG = "bash ops/rerank-service.sh verify"


def now_iso():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_atomic(d, name, text):
    fd, tmp = tempfile.mkstemp(dir=d, prefix=f".{name}.")
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(tmp, d / name)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def p95(values):
    s = sorted(values)
    return s[max(0, math.ceil(0.95 * len(s)) - 1)]


def read_day(path):
    """(list of total_ms, None) or (None, reason). A missing file is a day without traffic."""
    try:
        os.listdir(path.parent)  # an unreadable log dir must not read as "a day without traffic"
    except OSError as e:
        return None, f"log dir unreadable ({type(e).__name__})"
    if not path.exists():
        return [], None
    out = []
    try:
        with open(path, encoding="utf-8") as f:
            for n, line in enumerate(f, 1):
                try:
                    row = json.loads(line)
                except ValueError:
                    return None, f"line {n} is not JSON"
                if not isinstance(row, dict) or set(row) != KEYS or row.get("outcome") not in OUTCOMES \
                        or type(row.get("total_ms")) is not int or row["total_ms"] < 0:
                    return None, f"line {n} out of format"
                out.append(row["total_ms"])
    except (OSError, UnicodeDecodeError) as e:
        return None, f"unreadable ({type(e).__name__})"
    return out, None


def main(argv=None):
    ap = argparse.ArgumentParser(description="rerank-p95 evaluator (local alarms contract)")
    ap.add_argument("--log-dir", default="/var/log/onion-vps-rerank")
    ap.add_argument("--alarm-dir", default=str(pathlib.Path.home() / ".local/state/onion/alarms"))
    ap.add_argument("--day", help="YYYY-MM-DD (UTC); default: yesterday UTC")
    ap.add_argument("--systemctl", default="systemctl")
    a = ap.parse_args(argv)
    day = a.day or (datetime.datetime.now(datetime.timezone.utc).date() - datetime.timedelta(days=1)).isoformat()
    datetime.date.fromisoformat(day)
    alarm_dir = pathlib.Path(a.alarm_dir)
    alarm_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
    fail = None
    try:
        state = subprocess.run([a.systemctl, "is-active", UNIT], capture_output=True, text=True, timeout=20).stdout.strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        state = f"unmeasured ({type(e).__name__})"
    if state != "active":
        fail = (3, "down", f"{UNIT} is {state or '?'}: systemctl status {UNIT}; then {DIAG}")
    else:
        vals, why = read_day(pathlib.Path(a.log_dir) / f"requests-{day}.jsonl")
        if why:
            fail = (2, "log", f"requests-{day}.jsonl {why}: check the server log format; then {DIAG}")
        elif vals and p95(vals) > LIMIT_MS:
            fail = (1, "p95", f"p95 {p95(vals)} ms > {LIMIT_MS} ms over n={len(vals)} on {day}: {DIAG}")
    try:
        if fail:
            rc, stage, cure = fail
            write_atomic(alarm_dir, f"{SOURCE}.json", json.dumps(
                {"source": SOURCE, "ts": now_iso(), "rc": rc, "stage": stage, "cure": cure},
                ensure_ascii=False, separators=(",", ":")) + "\n")
            print(f"{SOURCE}: ALARM {stage} (rc {rc}): {cure}", file=sys.stderr)
            return 1
        write_atomic(alarm_dir, f"{SOURCE}.last-ok", now_iso() + "\n")
        try:
            (alarm_dir / f"{SOURCE}.json").unlink()
        except FileNotFoundError:
            pass
    except OSError as e:
        print(f"{SOURCE}: could not write the alarm: {e}", file=sys.stderr)
        return 2
    print(f"{SOURCE}: ok ({day})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
