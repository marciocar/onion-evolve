"""Servidor do Pódio: fila e cartões por HTTP + SSE, só em 127.0.0.1 e só para quem tem o token.

Segurança (RFC-0006 §9, architecture.md §6):
- escuta só em 127.0.0.1;
- toda resposta confere o Host (contra DNS rebinding);
- toda rota /api/* exige o token (cabeçalho X-Podium-Token, ou ?t= no SSE);
- toda escrita (e toda requisição com Origin) exige Origin igual ao do próprio servidor;
- CSP restrita, nosniff, no-referrer, no-store na API; estáticos só de static/, com validação de caminho.
"""
from __future__ import annotations

import hmac
import json
import os
import queue
import re
import secrets
import subprocess
import threading
import time
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

import card as cardmod
import runner as runnermod
import actions
import commands as cmdmod
import discovery
import health as healthmod
import mestra as mestramod
import wake as wakemod
import esteira as esteiramod
import helpers as helpersmod
import caderno as cadernomod
import ledger as ledgermod
import dia as diamod
import procmem
import quick as quickmod
import state as st
from ingest import Ingestor
from store import Store
from transcript import TranscriptReader, history as transcript_history

DEFAULT_PORT = 7801
LOOP_INTERVAL_S = 0.3
SSE_KEEPALIVE_S = 15
MAX_ENDED_LISTED = 20
PRUNE_EVERY_S = 3600
TMUX_CHECK_EVERY_S = 5
DISCOVERY_EVERY_S = 5
HEALTH_EVERY_S = 10
TMUX_GRACE_S = 15          # sessão recém-criada ainda pode não ter tmux listado
MAX_BODY = 64 * 1024
MAX_UPLOAD = 10 * 1024 * 1024
UPLOAD_TTL_S = 7 * 24 * 3600
IMAGE_MAGIC = [(b"\x89PNG\r\n\x1a\n", "png"), (b"\xff\xd8\xff", "jpg"), (b"GIF87a", "gif"), (b"GIF89a", "gif")]


def image_ext(data: bytes) -> str | None:
    """Tipo pela assinatura dos bytes (nunca pelo Content-Type declarado)."""
    for magic, ext in IMAGE_MAGIC:
        if data.startswith(magic):
            return ext
    if len(data) > 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def text_ok(data: bytes) -> bool:
    """Texto colado: UTF-8 válido e sem NUL (um binário disfarçado de texto não passa)."""
    if b"\0" in data:
        return False
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        return False
    return True


def save_upload(state_dir: Path, data: bytes, content_type: str = "") -> Path:
    if (content_type or "").split(";")[0].strip().lower() == "text/plain":
        if not text_ok(data):
            raise ValueError("texto colado precisa ser UTF-8, sem bytes nulos")
        ext = "txt"
    else:
        ext = image_ext(data)
    if ext is None:
        raise ValueError("só imagens PNG, JPEG, GIF ou WEBP, ou texto")
    d = Path(state_dir) / "uploads"
    d.mkdir(mode=0o700, exist_ok=True)
    path = d / f"{time.strftime('%Y%m%d-%H%M%S')}-{secrets.token_hex(6)}.{ext}"
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    return path


def prune_uploads(state_dir: Path, now: float) -> int:
    n = 0
    for p in (Path(state_dir) / "uploads").glob("*"):
        try:
            if p.is_file() and now - p.stat().st_mtime > UPLOAD_TTL_S:
                p.unlink()
                n += 1
        except OSError:
            pass
    return n
STATIC_DIR = Path(__file__).resolve().parent / "static"
TOKEN_NAME = "token"
SERVER_INFO_NAME = "server.json"
SESSION_ID_RE = re.compile(r"^[A-Za-z0-9-]{8,64}$")

CSP = ("default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data: blob:; connect-src 'self'; "
       "frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
MIME = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
        ".css": "text/css; charset=utf-8", ".svg": "image/svg+xml", ".png": "image/png", ".ico": "image/x-icon"}


MESTRA_TOKEN_NAME = "mestra-token"


def load_or_create_token(state_dir: Path, rotate: bool = False, name: str = TOKEN_NAME) -> str:
    path = Path(state_dir) / name
    if path.exists() and not rotate:
        tok = path.read_text().strip()
        if len(tok) >= 32:
            return tok
    tok = secrets.token_urlsafe(32)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(tok + "\n")
    os.chmod(path, 0o600)
    return tok


MESTRA_DIR = Path(__file__).resolve().parent / "mestra"


def prepare_mestra(state_dir: Path, repo: Path, extra: str = "") -> Path:
    """O papel da Mestra (prompt de sistema) e o comando curto que ela usa, gerados a cada subida do servidor:
    o papel acompanha o código do Pódio, e o caminho do ctl é o desta instalação."""
    ctl = Path(state_dir) / "mestra-ctl"
    script = Path(__file__).resolve().parent / "podium.py"
    ctl.write_text(f'#!/bin/sh\nexec python3 -I "{script}" --repo "{repo}" ctl "$@"\n')
    os.chmod(ctl, 0o700)
    role = Path(state_dir) / "mestra-role.md"
    text = (MESTRA_DIR / "ROLE.md.tmpl").read_text()
    role.write_text(text.replace("{repo}", str(repo)).replace("{ctl}", ".claude/podium/mestra-ctl") + extra)
    os.chmod(role, 0o600)
    return role


class App:
    """Estado vivo do servidor: ingestor, leitores de transcript, cartões e assinantes SSE."""

    def __init__(self, state_dir: Path, repo: Path, port: int, token: str, on_effect=None, runner=None):
        self.state_dir = Path(state_dir)
        self.repo = Path(repo)
        self.port = port
        self.token = token
        # A Mestra fala com o servidor com o token DELA: o ator vem da chave, não de um cabeçalho que ela
        # poderia forjar (RFC-0006 D15). Ler o token do maestro é vetado na sessão dela (hook, F10.2).
        self.mestra_token = load_or_create_token(self.state_dir, name=MESTRA_TOKEN_NAME)
        self.mestra = mestramod.Mestra(self.state_dir)
        self.caderno = cadernomod.Caderno(self.state_dir)
        self.ledger = ledgermod.Ledger(self.state_dir)
        self.dia = diamod.Dia(self.state_dir)
        self._page_day = None      # o maestro abriu a página hoje? (a troca da Mestra espera por isso)
        self._rotating = False
        self.mestra_role = prepare_mestra(self.state_dir, self.repo, self.caderno.role_section())
        self.waker = wakemod.Waker()
        self.esteira = esteiramod.Esteira(self.state_dir, esteiramod.Gh(self.repo))
        self.helpers = helpersmod.Helpers(self.repo, self.state_dir, lambda: self.mestra_role, on_done=self._helper_done)
        self._mestra_active = False
        self.store = Store(self.state_dir)
        self.ingestor = Ingestor(self.store, self.state_dir)
        self.readers: dict[str, TranscriptReader] = {}
        self.cards: dict[str, dict] = {}
        self.version = 0
        self.lock = threading.RLock()
        self.subscribers: list[queue.Queue] = []
        self.runner = runner
        if runner is not None:
            runner.mestra_role = self.mestra_role
        self.on_effect = on_effect or self._default_effect
        self._last_tmux_check = 0.0
        self._last_discovery = 0.0
        self._last_health = 0.0
        self._last_inotify = 0.0
        self._inotify = None
        self.health = None
        self.mem: dict[str, dict] = {}
        self._stop = threading.Event()
        self._last_prune = 0.0
        self.loop_errors = 0
        self.catalog = cmdmod.Catalog(self.repo)

    def _default_effect(self, eff) -> None:
        if eff[0] == "focus_out" and self.runner:
            try:
                self.runner.focus_out(eff[1])
            except runnermod.RunnerError:
                pass

    def update_session(self, sid: str, fn) -> dict | None:
        """Muda uma sessão no armazenamento (sob a mesma trava do laço) e republica o cartão."""
        with self.lock:
            s = self.store.get_session(sid)
            if not s:
                return None
            fn(s)
            self.store.put_session(s)
        self._rebuild({sid}, {sid: s}, time.time())
        return s

    def _check_tmux(self, sessions: dict, now: float) -> set[str]:
        """Sessão do Pódio cujo tmux sumiu sem SessionEnd (morto por fora) vira encerrada."""
        if not self.runner or now - self._last_tmux_check < TMUX_CHECK_EVERY_S:
            return set()
        self._last_tmux_check = now
        live = self.runner.live_slots()
        if live is None:
            return set()  # tmux ilegível: lacuna, nunca "todas morreram"
        gone = set()
        for sid, s in sessions.items():
            if (s["state"] != st.ENDED and s.get("slot") and not s.get("readonly")
                    and s["slot"] not in live and now - (s.get("last_event_ts") or 0) > TMUX_GRACE_S):
                s.update(state=st.ENDED, state_since=now, ended_reason="tmux_gone", stop_candidate_ts=None, pending=None)
                with self.lock:
                    self.store.put_session(s)
                gone.add(sid)
        return gone

    def _session_memory(self, sessions: dict) -> dict:
        """session_id → {gb, top}: a sessão inteira, com os filhos (testes, tsc)."""
        try:
            beacons = {f["pid"]: f["session_id"] for f in discovery.scan(self.repo)}
            raw = procmem.sample(beacons)
        except OSError:
            return {}
        out = {}
        for sid, s in sessions.items():
            if s.get("state") == st.ENDED:
                continue
            e = raw.get(sid) or (raw.get("slot:" + s["slot"]) if s.get("slot") else None)
            if e:
                out[sid] = {"gb": round(e["bytes"] / 2**30, 2), "cache_gb": round(e.get("cache", 0) / 2**30, 2), "source": e["source"],
                            "top": {"comm": e["top"]["comm"], "gb": round(e["top"]["bytes"] / 2**30, 2)} if e["top"] else None}
        return out

    def _discover(self, sessions: dict, now: float) -> set[str]:
        """Sessões abertas no terminal (sem hook): entram como só leitura; o estado vem do transcript."""
        if now - self._last_discovery < DISCOVERY_EVERY_S:
            return set()
        self._last_discovery = now
        try:
            found = {f["session_id"]: f for f in discovery.scan(self.repo)}
        except OSError:
            return set()
        changed = set()
        for sid, f in found.items():
            s = sessions.get(sid)
            if s and s.get("hooked"):
                continue  # os hooks já contam a história dela
            if s is None:
                s = st.new_session(sid)
                s["state_since"] = now
            reader = self.readers.get(sid)
            if reader is None or str(reader.path) != f["transcript_path"]:
                reader = self.readers[sid] = TranscriptReader(f["transcript_path"])
            reader.refresh()
            d = reader.digest
            new_state = st.WAITING_REPLY if d.phase == "idle" else st.WORKING
            before = (s.get("state"), s.get("state_since"), s.get("discovered"))
            s.update(discovered=True, readonly=True, slot=None, transcript_path=f["transcript_path"],
                     cwd=f["cwd"], pid=f["pid"], ended_reason=None)
            if s["state"] != new_state:
                s["state"], s["state_since"] = new_state, d.phase_ts or now
            s["last_event_ts"] = max(s.get("last_event_ts") or 0, d.phase_ts or 0) or now
            if before != (s["state"], s["state_since"], True):
                with self.lock:
                    self.store.put_session(s)
                sessions[sid] = s
                changed.add(sid)
        for sid, s in sessions.items():
            if s.get("discovered") and not s.get("hooked") and s["state"] != st.ENDED and sid not in found:
                s.update(state=st.ENDED, state_since=now, ended_reason="fechada no terminal")
                with self.lock:
                    self.store.put_session(s)
                changed.add(sid)
        return changed

    # --- laço de fundo ------------------------------------------------------------------------
    def step(self, now: float | None = None) -> set[str]:
        now = time.time() if now is None else now
        with self.lock:
            changed, effects = self.ingestor.run_once(now)
            sessions = {s["session_id"]: s for s in self.store.list_sessions()}
        dirty = set(changed) | self._check_tmux(sessions, now) | self._discover(sessions, now)
        # Toda sessão do banco precisa de cartão: ao reiniciar, as que não mudaram também aparecem
        # (medido: depois de reiniciar, só 1 de 9 sessões descobertas apareceu).
        with self.lock:
            dirty |= {sid for sid in sessions if sid not in self.cards}
        for sid, s in sessions.items():
            path = s.get("transcript_path")
            if not path or (s["state"] == st.ENDED and sid in self.cards and sid not in changed):
                continue
            reader = self.readers.get(sid)
            if reader is None or str(reader.path) != path:
                reader = self.readers[sid] = TranscriptReader(path)
            if reader.refresh():
                dirty.add(sid)
        self._rebuild(dirty, sessions, now)
        try:
            self._wake(now)
        except Exception:  # acordar a Mestra nunca derruba o laço
            self.loop_errors += 1
        try:
            self._confirm_by_box(sessions, now)
        except Exception:
            self.loop_errors += 1
        for eff in effects:
            try:
                self.on_effect(eff)
            except Exception:  # um efeito que falha não derruba o laço
                self.loop_errors += 1
        if now - self._last_health >= HEALTH_EVERY_S:
            self._last_health = now
            try:
                if now - self._last_inotify >= healthmod.INOTIFY_EVERY_S:
                    self._last_inotify = now
                    self._inotify = healthmod.inotify_instances(Path("/proc"), os.getuid())
                self.health = healthmod.sample(inotify=self._inotify)
                self.mem = self._session_memory(sessions)
                self._publish({"type": "health", "health": self.health, "mem": self.mem})
            except Exception:
                self.loop_errors += 1
        if now - self._last_prune > PRUNE_EVERY_S:
            self.store.prune_events(now)
            prune_uploads(self.state_dir, now)
            self._last_prune = now
        return dirty

    def _rebuild(self, sids, sessions: dict, now: float) -> None:
        for sid in sids:
            s = sessions.get(sid)
            if not s:
                continue
            reader = self.readers.get(sid)
            c = cardmod.build(s, reader.digest if reader and reader.loaded else None, self.repo, now)
            with self.lock:
                self.cards[sid] = c
                self.version += 1
                ver = self.version
            self._publish({"type": "session", "version": ver, "build": self.build_id(), "session": cardmod.summary(c)})

    def run_loop(self) -> None:
        while not self._stop.is_set():
            try:
                self.step()
            except Exception:
                self.loop_errors += 1
            self._stop.wait(LOOP_INTERVAL_S)

    def stop(self) -> None:
        self._stop.set()
        with self.lock:
            for q in self.subscribers:
                q.put(None)

    # --- leitura para a API -------------------------------------------------------------------
    @staticmethod
    def build_id() -> str:
        """Muda quando os arquivos da página mudam: a página aberta percebe e se recarrega."""
        parts = []
        for f in sorted(STATIC_DIR.glob("*")):
            try:
                st_ = f.stat()
                parts.append(f"{f.name}:{st_.st_mtime_ns}:{st_.st_size}")
            except OSError:
                pass
        import hashlib
        return hashlib.sha1("|".join(parts).encode()).hexdigest()[:12]

    def snapshot(self) -> dict:
        with self.lock:
            cards = list(self.cards.values())
            ver = self.version
        live = [c for c in cards if c["state"] != st.ENDED]
        ended = sorted((c for c in cards if c["state"] == st.ENDED), key=lambda c: c.get("state_since") or 0,
                       reverse=True)[:MAX_ENDED_LISTED]
        waiting = sorted((c for c in live if c["state"] in st.WAITING_STATES and not c.get("parked")
                          and not (c.get("slot") or "").startswith("mestra")),
                         key=lambda c: (c.get("state_since") or 0, c["session_id"]))
        return {
            "version": ver,
            "now": time.time(),
            "repo": self.repo.name,
            "build": self.build_id(),
            "health": self.health,
            "mem": self.mem,
            "queue": [c["session_id"] for c in waiting],
            "sessions": [cardmod.summary(c) for c in live + ended],
            "mestra": self.mestra_view(),
            "esteira": self.esteira.view(),
            "delegation": self.esteira.view_delegation(),
            "advisory": self.esteira.advisory(),
            "caderno": self.caderno.view(),
        }

    # --- esteira de merge (F11) ------------------------------------------------------------------
    ESTEIRA_EVERY_S = 10

    def esteira_loop(self) -> None:
        """Thread própria: o `gh` leva segundos e não pode segurar o laço principal."""
        while not self._stop.is_set():
            try:
                self.esteira_tick(time.time())
            except Exception:
                self.loop_errors += 1
            self._stop.wait(self.ESTEIRA_EVERY_S)

    def _slot_of(self, sid: str) -> str:
        s = self.store.get_session(sid) or {}
        if not s.get("slot") or s.get("readonly"):
            raise esteiramod.EsteiraError("a sessão dona do PR não está no Pódio (aberta fora dele ou sem tmux)")
        return s["slot"]

    def esteira_tick(self, now: float) -> str | None:
        if self.runner is None:
            return None
        with self.lock:
            cards = dict(self.cards)
        ev = self.esteira.tick(cards, lambda sid, text: self.runner.type_text(self._slot_of(sid), text),
                               lambda sid: self.runner.end(self._slot_of(sid)), now)
        if ev:
            b = self.esteira.view() or {}
            self.mestra.log("podio", "esteira", None, ok=b.get("status") != "halted", detail=ev, title="Esteira")
            self.ledger.add("esteira", event=ev, status=b.get("status"))
            self._publish({"type": "esteira", "esteira": b, "delegation": self.esteira.view_delegation(),
                           "advisory": self.esteira.advisory()})
            self.tell_mestra(f"[Pódio · esteira] {ev}." + (" A esteira PAROU: leve ao maestro o diagnóstico e a sua "
                                                            "recomendação (podium ctl esteira status)." if b.get("status") == "halted" else ""))
        return ev

    def tell_mestra(self, text: str) -> None:
        """Recado do Pódio à Mestra, se ela estiver aberta, não pausada e parada no prompt (senão fica no registro)."""
        with self.lock:
            m = self.waker.mestra_card(dict(self.cards))
        if m and not self.mestra.paused and m.get("state") == "waiting_reply" and self.runner is not None:
            try:
                self.runner.type_text("mestra", text)
            except runnermod.RunnerError:
                self.loop_errors += 1

    def find_session_for_pr(self, pr: int) -> str | None:
        with self.lock:
            cards = list(self.cards.values())
        live = [c for c in cards if c.get("state") != "ended" and not (c.get("slot") or "").startswith("mestra")
                and any(int(p.get("number") or 0) == int(pr) for p in c.get("recent_prs") or [])]
        return max(live, key=lambda c: c.get("state_since") or 0)["session_id"] if len(live) >= 1 else None

    BOX_CHECK_AFTER_S = 8
    BOX_CHECK_EVERY_S = 10

    def _confirm_by_box(self, sessions: dict, now: float) -> None:
        """Mensagem sem confirmação há alguns segundos: se a caixa de entrada da sessão está vazia, ela foi entregue.
        Medido em 2026-11-29: mensagem enviada com a sessão trabalhando entra na fila do Claude Code e é entregue no
        meio do turno, sem UserPromptSubmit nem pedido gravado; o cartão ficava em "ainda não confirmou" para sempre."""
        if self.runner is None or now - getattr(self, "_last_box_check", 0) < self.BOX_CHECK_EVERY_S:
            return
        self._last_box_check = now
        for sid, s in sessions.items():
            ts = s.get("pending_reply_ts")
            if not ts or now - ts < self.BOX_CHECK_AFTER_S or not s.get("slot") or s.get("readonly"):
                continue
            if s.get("state") in (st.WAITING_PERMISSION, st.WAITING_QUESTION):
                continue  # num menu, a caixa não diz nada; o aviso segue
            try:
                if not self.runner.input_has_text(s["slot"]):
                    self.update_session(sid, lambda x: x.update(pending_reply_ts=None))
            except runnermod.RunnerError:
                continue

    def _wake(self, now: float) -> None:
        """Sessão que parou esperando o maestro vai primeiro à Mestra (D14), num aviso agrupado."""
        with self.lock:
            cards = dict(self.cards)
        asked = {sid for sid, v in self.mestra.view_sessions().items() if v.get("ask")}
        self.waker.observe(cards, now, skip=asked)
        if self.runner is not None:  # ajudantes: inicia as que couberem (menos com a máquina apertada)
            for job in self.helpers.tick((self.health or {}).get("level", 0)):
                self.mestra.log("podio", "ajudante", job["sid"], ok=True, detail=f"{job['mode']}: começou", title=job["slot"])
                self.publish_mestra()
        # escalada de sessão que já andou (o maestro respondeu pelo terminal, ou ela encerrou) se fecha sozinha
        stale = [e["sid"] for e in self.mestra.escalations()
                 if (cards.get(e["sid"]) or {}).get("state") not in wakemod.WAITING]
        for sid in stale:
            self.ledger.add("decision", sid=sid, title=(cards.get(sid) or {}).get("title"), chosen=None, agreed=None,
                            chosen_text="", how="fora do Pódio (terminal, ou a sessão seguiu)")
            self.mestra.resolve(sid)
        if stale:
            self.publish_mestra()
        m = self.waker.mestra_card(cards)
        touched = (self.mestra.data.get("sessions", {}).get(m["session_id"], {}) or {}).get("touched") if m else None
        sids = self.waker.due(cards, self.mestra.paused, touched, now)
        # `sids` vazio com recado pendente ainda é entrega (medido em 2026-11-29: o pedido de fechamento e os recados das
        # ajudantes ficavam parados, porque a lista vazia contava como "nada a entregar")
        if sids is not None and self.runner is not None:
            msg = self.waker.message(sids, cards)
            try:
                self.runner.type_text("mestra", msg)
                self.waker.delivered(now)
                self.mestra.log("podio", "wake", m["session_id"], ok=True, detail=msg, title="Mestra")
            except runnermod.RunnerError as e:
                self.mestra.log("podio", "wake", m["session_id"], ok=False, detail=str(e), title="Mestra")
        self._day_cycle(cards, m, now)
        active = self.waker.active(cards, self.mestra.paused, now)
        if active != self._mestra_active or sids is not None:
            self._mestra_active = active
            self.publish_mestra()

    def caderno_changed(self, item: dict) -> None:
        """Decisão do maestro sobre uma lição: o papel é regerado (as ajudantes já nascem com ele) e a Mestra
        principal recebe um recado, para a lição valer agora, sem esperar ela reiniciar."""
        self.mestra_role = prepare_mestra(self.state_dir, self.repo, self.caderno.role_section())
        if self.runner is not None:
            self.runner.mestra_role = self.mestra_role
        if item["status"] == "approved" and item.get("scope") == "geral" and not item.get("diary"):
            try:  # ponte para o /meta:diary (D22): vira migalha do diário do Onion e o índice é regerado
                path = cadernomod.diary_entry(self.repo, item)
                item["diary"] = str(path)
                self.caderno._save()
                idx = self.repo / ".claude" / "validation" / "diary-index.sh"
                if idx.is_file():
                    subprocess.run(["bash", str(idx)], cwd=str(self.repo), capture_output=True, timeout=60, check=False)
                self.mestra.log("podio", "diario", None, ok=True, detail=f"{item['id']} → {path.name}", title="Caderno")
            except Exception as e:  # noqa: BLE001
                self.mestra.log("podio", "diario", None, ok=False, detail=str(e)[:200], title="Caderno")
        verb = {"approved": "aprovou", "retired": "aposentou", "discarded": "descartou"}.get(item["status"], item["status"])
        self.waker.note(f"O maestro {verb} a lição {item['id']} do caderno: \"{item['text']}\"."
                        + (" Ela vale como regra a partir de agora." if item["status"] == "approved" else ""))

    def _helper_done(self, job: dict, rc, tail: str) -> None:
        """Ajudante terminou. Se não entregou no cartão (o pedido segue pendente), o cartão recebe uma nota com o fim
        do que ela escreveu: nunca fica preso em "Mestra analisando…"."""
        pending = (self.mestra.view_sessions().get(job["sid"]) or {}).get("ask")
        if pending:
            self.mestra.report(job["sid"], "nota", f"A ajudante terminou sem entregar no cartão (saída {rc}). O fim do que "
                                                   f"ela escreveu:\n\n{tail.strip()[-1200:] or '(nada)'}")
        self.mestra.log("podio", "ajudante", job["sid"], ok=not pending, title=job["slot"],
                        detail=f"{job['mode']}: terminou ({rc})" + ("; sem entregar" if pending else ""))
        rep = (self.mestra.view_sessions().get(job["sid"]) or {}).get("report") or {}
        esc = next((e for e in self.mestra.escalations() if e["sid"] == job["sid"]), None)
        what = (f"escalou ao maestro: {esc['summary'][:200]}" if esc else
                f"deixou no cartão: {(rep.get('text') or '')[:300]}" if rep else "não entregou nada")
        self.waker.note(f"Uma ajudante terminou o pedido \"{job['mode']}\" na sessão {job['slot']} e {what}. Se ela "
                        "disse que o PR está pronto para a esteira, encaixe-o na ordem da fila combinada com o maestro.")
        self.publish_mestra()

    def _day_cycle(self, cards: dict, m: dict | None, now: float) -> None:
        """Fechamento às 20h e Mestra nova de manhã (F12.2/F12.4). Nunca troca a Mestra sem nota de passagem."""
        if not m or self.mestra.paused or self.runner is None:
            return
        if not self.dia.data.get("mestra_day"):
            self.dia.mestra_started(now)  # Mestra já aberta antes deste código: é a de hoje (fecha às 20h, troca amanhã)
        ctl = ".claude/podium/mestra-ctl"
        if self.dia.closing_due(now):
            self.waker.note(diamod.CLOSING.format(hora=time.strftime("%H:%M", time.localtime(now)), ctl=ctl))
            self.dia.closing_asked(now)
            self.mestra.log("podio", "fechamento", m["session_id"], ok=True, detail="pedido de fechamento do dia", title="Mestra")
            return
        if self._page_day != diamod.today(now) or not self.dia.rotation_due(now) or self._rotating:
            return
        if not self.dia.wrote_since_start():  # a Mestra antiga não fechou o dia: pede o fechamento antes de trocar
            if self.dia.data.get("closing_asked") != diamod.today(now):
                self.waker.note(diamod.CLOSING.format(hora="antes da troca de Mestra", ctl=ctl))
                self.dia.closing_asked(now)
            return
        if m.get("state") != "waiting_reply" or m.get("pending") or m.get("background"):
            return
        self._rotating = True
        threading.Thread(target=self._rotate_mestra, args=(m["session_id"],), daemon=True).start()

    def _rotate_mestra(self, old_sid: str) -> None:
        try:
            self.runner.end("mestra")
            for _ in range(300):
                if not self.runner.exists("mestra"):
                    break
                time.sleep(0.1)
            else:
                self.mestra.log("podio", "nova_mestra", old_sid, ok=False, detail="a Mestra antiga não fechou", title="Mestra")
                return
            time.sleep(1)
            self.update_session(old_sid, lambda x: x.update(state=st.ENDED, ended_reason="troca do dia (Mestra nova)"))
            actions.mestra_start(self)
            self.mestra.log("podio", "nova_mestra", None, ok=True, detail="Mestra nova do dia, com a nota de passagem",
                            title="Mestra")
        except Exception as e:  # noqa: BLE001
            self.mestra.log("podio", "nova_mestra", old_sid, ok=False, detail=str(e)[:200], title="Mestra")
        finally:
            self._rotating = False

    def mestra_view(self) -> dict:
        """O que a tela inicial e o `podium ctl` precisam da Mestra: pausa, escaladas e o registro."""
        return {"paused": self.mestra.paused, "escalations": self.mestra.escalations(),
                "history": self.mestra.history(30), "sessions": self.mestra.view_sessions(),
                "active": self._mestra_active, "inbox": list(self.waker.inbox), "grace_s": wakemod.STUCK_S,
                "helpers": self.helpers.view(), "dia": self.dia.view(), "proposals": self.mestra.proposals()}

    def publish_mestra(self) -> None:
        self._publish({"type": "mestra", "mestra": self.mestra_view()})

    def get_card(self, sid: str) -> dict | None:
        with self.lock:
            return self.cards.get(sid)

    # --- SSE -----------------------------------------------------------------------------------
    def subscribe(self) -> queue.Queue:
        q: queue.Queue = queue.Queue(maxsize=1000)
        with self.lock:
            self.subscribers.append(q)
        return q

    def unsubscribe(self, q: queue.Queue) -> None:
        with self.lock:
            if q in self.subscribers:
                self.subscribers.remove(q)

    def _publish(self, msg: dict) -> None:
        with self.lock:
            subs = list(self.subscribers)
        for q in subs:
            try:
                q.put_nowait(msg)
            except queue.Full:  # assinante lento demais: derruba, a página reconecta e recebe o retrato
                self.unsubscribe(q)
                try:
                    q.get_nowait()  # abre espaço para o sinal de encerrar
                except queue.Empty:
                    pass
                try:
                    q.put_nowait(None)
                except queue.Full:
                    pass


def make_handler(app: App):
    allowed_hosts = {f"127.0.0.1:{app.port}", f"localhost:{app.port}"}
    allowed_origins = {f"http://{h}" for h in allowed_hosts}

    class Handler(BaseHTTPRequestHandler):
        server_version = "Podium"
        sys_version = ""
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt, *args):  # sem log de acesso: a URL do SSE carrega o token
            pass

        # --- respostas ----------------------------------------------------------------------
        def _headers(self, status: int, ctype: str, length: int | None, api: bool) -> None:
            self.send_response(status)
            self.send_header("Content-Type", ctype)
            if length is not None:
                self.send_header("Content-Length", str(length))
            self.send_header("Content-Security-Policy", CSP)
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Cross-Origin-Resource-Policy", "same-origin")
            self.send_header("Cache-Control", "no-store" if api else "no-cache")
            self.end_headers()

        def _json(self, status: int, obj) -> None:
            body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
            self._headers(status, "application/json; charset=utf-8", len(body), api=True)
            if self.command != "HEAD":
                self.wfile.write(body)

        def _error(self, status: int, msg: str) -> None:
            self._json(status, {"error": msg})

        # --- conferências -------------------------------------------------------------------
        def _host_ok(self) -> bool:
            return self.headers.get("Host", "") in allowed_hosts

        def _origin_ok(self, write: bool) -> bool:
            origin = self.headers.get("Origin")
            if origin is None:
                return not write
            return origin in allowed_origins

        def _token_ok(self, query: dict) -> bool:
            given = (self.headers.get("X-Podium-Token") or (query.get("t") or [""])[0]).encode()
            if given and hmac.compare_digest(given, app.token.encode()):
                hdr = self.headers.get("X-Podium-Actor") or "maestro"
                self.actor = hdr if hdr in ("maestro", "terminal") else "maestro"
                return True
            if given and hmac.compare_digest(given, app.mestra_token.encode()):
                self.actor = "mestra"
                return True
            return False

        def _guard(self, write: bool) -> tuple[str, dict] | None:
            if not self._host_ok():
                self._error(HTTPStatus.FORBIDDEN, "host não permitido")
                return None
            parts = urlsplit(self.path)
            query = parse_qs(parts.query)
            if not self._origin_ok(write):
                self._error(HTTPStatus.FORBIDDEN, "origem não permitida")
                return None
            if parts.path.startswith("/api/") and not self._token_ok(query):
                self._error(HTTPStatus.UNAUTHORIZED, "token ausente ou inválido")
                return None
            return parts.path, query

        # --- métodos ------------------------------------------------------------------------
        def do_GET(self):
            g = self._guard(write=False)
            if g is None:
                return
            path, _ = g
            if path == "/" or path == "/index.html":
                return self._static("index.html")
            if path.startswith("/static/"):
                return self._static(path[len("/static/"):])
            if path == "/api/sessions":
                return self._json(HTTPStatus.OK, app.snapshot())
            if path == "/api/events":
                return self._sse()
            if path == "/api/mestra":
                return self._json(HTTPStatus.OK, app.mestra_view())
            if path == "/api/livro":
                day = (parse_qs(urlsplit(self.path).query).get("dia") or [None])[0]
                start, end = ledgermod.day_bounds(day)
                return self._json(HTTPStatus.OK, {"summary": app.ledger.summary(day), "events": app.ledger.read(start, end)})
            if path == "/api/painel":  # "como ela vem indo" (D23): hoje e os últimos 7 dias, mais o caderno
                cad = app.caderno.view()
                return self._json(HTTPStatus.OK, {
                    "hoje": app.ledger.summary(), "semana": app.ledger.summary(days=7),
                    "licoes": {s: sum(1 for i in cad if i["status"] == s) for s in ("approved", "discarded", "proposed", "retired")}})
            if path == "/api/caderno":
                return self._json(HTTPStatus.OK, {"caderno": app.caderno.view()})
            if path == "/api/esteira":
                return self._json(HTTPStatus.OK, {"esteira": app.esteira.view(),
                                                  "delegation": app.esteira.view_delegation(),
                                                  "advisory": app.esteira.advisory()})
            if path == "/api/commands":
                return self._json(HTTPStatus.OK, {"commands": app.catalog.get()})
            if path == "/api/quick":
                return self._json(HTTPStatus.OK, {"items": quickmod.load(app.state_dir)})
            hm = re.fullmatch(r"/api/sessions/([A-Za-z0-9-]{8,64})/history", path)
            if hm:
                s = app.store.get_session(hm.group(1))
                if not s or not s.get("transcript_path"):
                    return self._error(HTTPStatus.NOT_FOUND, "sessão não encontrada")
                return self._json(HTTPStatus.OK, {"turns": transcript_history(s["transcript_path"], 6)})
            m = re.fullmatch(r"/api/sessions/([^/]+)(/pane)?", path)
            if m:
                sid = m.group(1)
                if not SESSION_ID_RE.fullmatch(sid):
                    return self._error(HTTPStatus.NOT_FOUND, "sessão não encontrada")
                if m.group(2):
                    c = app.get_card(sid)
                    if not c or not c.get("slot") or not app.runner:
                        return self._error(HTTPStatus.NOT_FOUND, "esta sessão não tem tmux do Pódio")
                    return self._json(HTTPStatus.OK, {"tmux": app.runner.tmux_name(c["slot"]),
                                                      "attach": app.runner.attach_hint(c["slot"]),
                                                      "attach_windows": app.runner.attach_hint_windows(c["slot"]),
                                                      "text": app.runner.pane(c["slot"])})
                c = app.get_card(sid)
                return self._json(HTTPStatus.OK, c) if c else self._error(HTTPStatus.NOT_FOUND, "sessão não encontrada")
            return self._error(HTTPStatus.NOT_FOUND, "rota não encontrada")

        do_HEAD = do_GET

        def do_POST(self):
            g = self._guard(write=True)
            if g is None:
                return
            path, _ = g
            try:
                length = int(self.headers.get("Content-Length") or 0)
            except ValueError:
                return self._error(HTTPStatus.BAD_REQUEST, "Content-Length inválido")
            if path == "/api/uploads":
                if length <= 0 or length > MAX_UPLOAD:
                    return self._error(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, "anexo vazio ou maior que 10 MB")
                try:
                    saved = save_upload(app.state_dir, self.rfile.read(length), self.headers.get("Content-Type") or "")
                except ValueError as e:
                    return self._error(HTTPStatus.UNSUPPORTED_MEDIA_TYPE, str(e))
                return self._json(HTTPStatus.CREATED, {"path": str(saved), "name": saved.name})
            if length > MAX_BODY:
                return self._error(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, "corpo grande demais")
            try:
                body = json.loads(self.rfile.read(length) or b"{}") if length else {}
            except ValueError:
                return self._error(HTTPStatus.BAD_REQUEST, "JSON inválido")
            if not isinstance(body, dict):
                return self._error(HTTPStatus.BAD_REQUEST, "JSON inválido")
            if path == "/api/quick":
                try:
                    return self._json(HTTPStatus.OK, {"items": quickmod.save(app.state_dir, body.get("items"))})
                except ValueError as e:
                    return self._error(HTTPStatus.BAD_REQUEST, str(e))
            if path.startswith("/api/esteira/"):
                actor = getattr(self, "actor", "maestro")
                what = path.rsplit("/", 1)[1]
                try:
                    if what == "propose":
                        prs = []
                        for it in body.get("prs") or []:
                            sid = it.get("sid") or app.find_session_for_pr(int(it["pr"]))
                            prs.append({"pr": int(it["pr"]), "sid": sid})
                        out = app.esteira.propose(prs, by=actor)
                    elif what == "advisory":
                        if actor == "mestra":
                            return self._error(HTTPStatus.FORBIDDEN, "check só aviso é decisão do maestro")
                        app.esteira.set_advisory(str(body.get("name") or ""), str(body.get("why") or ""),
                                                 bool(body.get("remove")))
                        out = app.esteira.view() or {}
                    elif what in ("approve", "cancel", "delegate", "revoke"):
                        if actor == "mestra":
                            return self._error(HTTPStatus.FORBIDDEN, "aprovar, cancelar e delegar são do maestro")
                        if what == "delegate":
                            sids = [str(s) for s in body.get("sids") or []]
                            lt = time.localtime()
                            end_of_day = time.mktime((lt.tm_year, lt.tm_mon, lt.tm_mday, 23, 59, 59, 0, 0, -1))
                            until = None if body.get("forever") else float(body.get("until") or end_of_day)
                            app.esteira.delegate(sids, until, everything=bool(body.get("all")))
                            out = app.esteira.view() or {}
                        elif what == "revoke":
                            app.esteira.revoke("revogada pelo maestro")
                            out = app.esteira.view() or {}
                        else:
                            out = app.esteira.approve() if what == "approve" else app.esteira.cancel()
                    else:
                        return self._error(HTTPStatus.NOT_FOUND, "rota não encontrada")
                except (esteiramod.EsteiraError, KeyError, ValueError, TypeError) as e:
                    return self._error(HTTPStatus.CONFLICT, str(e))
                d = app.esteira.view_delegation() or {}
                detail = (("todas as sessões" if d.get("all") else f"{len(d.get('sids', []))} tasks")
                          + (" sem prazo" if d.get("until") is None else f" até {time.strftime('%H:%M', time.localtime(d['until']))}")
                          if what == "delegate" else "revogada" if what == "revoke" else
                          f"{len(out.get('items', []))} PRs" + (" · aprovado pela delegação do maestro"
                                                               if out.get("approved_by") == "delegação do maestro" else ""))
                app.mestra.log(actor, "esteira_" + what, None, ok=True, detail=detail, title="Esteira")
                app._publish({"type": "esteira", "esteira": app.esteira.view(),
                              "delegation": app.esteira.view_delegation(), "advisory": app.esteira.advisory()})
                app.publish_mestra()
                return self._json(HTTPStatus.OK, out)
            if path.startswith("/api/propostas"):
                actor = getattr(self, "actor", "maestro")
                parts = path.strip("/").split("/")  # api, propostas[, <id>, open|dismiss]
                try:
                    if len(parts) == 2:
                        out = app.mestra.propose_task(str(body.get("task_id") or ""), str(body.get("title") or ""),
                                                      str(body.get("url") or ""), str(body.get("why") or ""))
                    elif len(parts) == 4 and parts[3] in ("open", "dismiss"):
                        if actor == "mestra":
                            return self._error(HTTPStatus.FORBIDDEN, "abrir sessão para uma task é do maestro")
                        out = app.mestra.close_proposal(parts[2], "opened" if parts[3] == "open" else "dismissed")
                        if parts[3] == "open":
                            out = {**out, "session": actions.open_task_session(app, out)}
                    else:
                        return self._error(HTTPStatus.NOT_FOUND, "rota não encontrada")
                except (mestramod.Refused, runnermod.RunnerError) as e:
                    return self._error(HTTPStatus.CONFLICT, str(e))
                app.mestra.log(actor, "proposta", None, ok=True, detail=f"{out['id']} {out['status']}: {out['title'][:120]}",
                               title="Trabalho novo")
                app.publish_mestra()
                return self._json(HTTPStatus.OK, out)
            if path == "/api/dia/passagem":
                try:
                    note = app.dia.set_passagem(str(body.get("text") or ""))
                except ValueError as e:
                    return self._error(HTTPStatus.CONFLICT, str(e))
                app.mestra.log(getattr(self, "actor", "maestro"), "passagem", None, ok=True, detail=note["text"][:200], title="Mestra")
                app.publish_mestra()
                return self._json(HTTPStatus.OK, note)
            if path.startswith("/api/caderno/"):
                actor = getattr(self, "actor", "maestro")
                what = path.rsplit("/", 1)[1]
                try:
                    if what == "propose":
                        out = app.caderno.propose(str(body.get("text") or ""), str(body.get("evidence") or ""),
                                                  str(body.get("scope") or "repo"), by=actor)
                    elif what == "decide":
                        if actor == "mestra":
                            return self._error(HTTPStatus.FORBIDDEN, "só o maestro aprova, edita ou aposenta uma lição")
                        out = app.caderno.decide(str(body.get("id") or ""), str(body.get("what") or ""), body.get("text"))
                        app.caderno_changed(out)
                    else:
                        return self._error(HTTPStatus.NOT_FOUND, "rota não encontrada")
                except cadernomod.CadernoError as e:
                    return self._error(HTTPStatus.CONFLICT, str(e))
                app.mestra.log(actor, "caderno_" + what, None, ok=True, detail=f"{out['id']} {out['status']}: {out['text'][:120]}",
                               title="Caderno")
                app._publish({"type": "caderno", "caderno": app.caderno.view()})
                return self._json(HTTPStatus.OK, out)
            if path == "/api/mestra/start":
                if getattr(self, "actor", "maestro") == "mestra":
                    return self._error(HTTPStatus.FORBIDDEN, "só o maestro inicia a Mestra")
                try:
                    status, out = actions.mestra_start(app)
                except runnermod.RunnerError as e:
                    return self._error(HTTPStatus.CONFLICT, str(e))
                return self._json(status, out)
            if path == "/api/mestra":
                if getattr(self, "actor", "maestro") == "mestra":
                    return self._error(HTTPStatus.FORBIDDEN, "só o maestro pausa ou retoma a Mestra")
                app.mestra.set_paused(bool(body.get("paused")))
                app.publish_mestra()
                return self._json(HTTPStatus.OK, app.mestra_view())
            try:
                status, out = actions.dispatch(app, path, body, getattr(self, "actor", "maestro"))
            except runnermod.RunnerError as e:
                return self._error(HTTPStatus.CONFLICT, str(e))
            return self._json(status, out)

        def _static(self, rel: str) -> None:
            try:
                target = (STATIC_DIR / rel).resolve()
            except (OSError, ValueError):
                return self._error(HTTPStatus.NOT_FOUND, "arquivo não encontrado")
            if STATIC_DIR.resolve() not in target.parents or not target.is_file():
                return self._error(HTTPStatus.NOT_FOUND, "arquivo não encontrado")
            body = target.read_bytes()
            self._headers(HTTPStatus.OK, MIME.get(target.suffix, "application/octet-stream"), len(body), api=False)
            if self.command != "HEAD":
                self.wfile.write(body)

        def _sse(self) -> None:
            self.close_connection = True
            self._headers(HTTPStatus.OK, "text/event-stream; charset=utf-8", None, api=True)
            if getattr(self, "actor", "maestro") != "mestra":
                app._page_day = diamod.today()  # o maestro abriu a página hoje: a troca de Mestra pode acontecer
            q = app.subscribe()
            try:
                self._sse_send("snapshot", app.snapshot())
                last = time.time()
                while True:
                    try:
                        msg = q.get(timeout=1.0)
                    except queue.Empty:
                        msg = False
                    if msg is None:
                        break
                    if msg:
                        self._sse_send(msg["type"], msg)
                        last = time.time()
                    elif time.time() - last >= SSE_KEEPALIVE_S:
                        self.wfile.write(b": keepalive\n\n")
                        self.wfile.flush()
                        last = time.time()
            except (BrokenPipeError, ConnectionResetError, OSError):
                pass
            finally:
                app.unsubscribe(q)

        def _sse_send(self, event: str, data) -> None:
            payload = json.dumps(data, ensure_ascii=False)
            self.wfile.write(f"event: {event}\ndata: {payload}\n\n".encode("utf-8"))
            self.wfile.flush()

    return Handler


class PodiumServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def start(state_dir: Path, repo: Path, port: int = DEFAULT_PORT, rotate_token: bool = False, on_effect=None,
          runner=None):
    """Sobe servidor e laço em threads; devolve (app, httpd, url). Porta 0 = efêmera (testes)."""
    token = load_or_create_token(state_dir, rotate_token)
    httpd = PodiumServer(("127.0.0.1", port), None)
    real_port = httpd.server_address[1]
    if runner is None and runnermod.available():
        runner = runnermod.Runner(repo)
    app = App(state_dir, repo, real_port, token, on_effect, runner)
    httpd.RequestHandlerClass = make_handler(app)
    app.step()  # retrato inicial antes de aceitar conexões
    threading.Thread(target=app.run_loop, name="podium-loop", daemon=True).start()
    threading.Thread(target=app.esteira_loop, name="podium-esteira", daemon=True).start()
    threading.Thread(target=httpd.serve_forever, name="podium-http", daemon=True).start()
    info = {"pid": os.getpid(), "port": real_port, "started": time.time(), "repo": str(repo)}
    (Path(state_dir) / SERVER_INFO_NAME).write_text(json.dumps(info))
    return app, httpd, f"http://localhost:{real_port}/#t={token}"


def shutdown(app: App, httpd) -> None:
    app.stop()
    httpd.shutdown()
    httpd.server_close()
    app.store.close()
    try:
        (app.state_dir / SERVER_INFO_NAME).unlink()
    except FileNotFoundError:
        pass
