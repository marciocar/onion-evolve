"""As regras da Mestra valem no servidor (RFC-0006 D15): assinatura, o que é só do maestro, "sua vez",
insistência, pausa, escaladas e o registro. Com o dispatch de verdade e um runner falso."""
import json
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import actions
import mestra as mestramod
import state as st
from runner import RunnerError
from store import Store

SID = "bbbb1111-2222-3333-4444-555566667777"
Q = {"questions": [{"question": "Onde vai o PR?", "options": [{"label": "Origem"}, {"label": "Upstream"}]}]}


class FakeRunner:
    def __init__(self): self.calls = []
    def press(self, slot, key): self.calls.append(("press", slot, key))
    def type_text(self, slot, text): self.calls.append(("type", slot, text))
    def interrupt(self, slot): self.calls.append(("esc", slot))
    def end(self, slot): self.calls.append(("end", slot))


class App:
    def __init__(self, d):
        self.state_dir = Path(d); self.store = Store(self.state_dir); self.runner = FakeRunner()
        self.mestra = mestramod.Mestra(self.state_dir)
        self.card = {"title": "Relatórios", "last_answer": {"text": "Posso seguir para a fase 3?"}}
    def update_session(self, sid, fn):
        s = self.store.get_session(sid); fn(s); self.store.put_session(s); return s
    def get_card(self, sid): return self.card


class MestraRulesTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.app = App(self.tmp.name)
        self.addCleanup(self.app.store.close)
        self.put(st.WAITING_REPLY)

    def put(self, state, pending=None):
        s = st.new_session(SID); s.update(state=state, slot="lab", readonly=False, state_since=1, pending=pending)
        self.app.store.put_session(s)

    def as_mestra(self, path, body):
        return actions.dispatch(self.app, f"/api/sessions/{SID}/{path}", body, "mestra")

    def as_maestro(self, path, body):
        return actions.dispatch(self.app, f"/api/sessions/{SID}/{path}", body, "maestro")

    def typed(self):
        return [c[2] for c in self.app.runner.calls if c[0] == "type"]

    def test_message_is_signed_and_logged(self):
        self.as_mestra("reply", {"text": "pode seguir"})
        self.assertEqual(self.typed(), ["[Mestra] pode seguir"])
        log = self.app.mestra.history()
        self.assertEqual((log[0]["action"], log[0]["ok"], log[0]["title"]), ("reply", True, "Relatórios"))
        self.assertEqual(self.app.mestra.view_sessions()[SID]["last"]["text"], "[Mestra] pode seguir")

    def test_only_maestro_things_are_refused(self):
        self.put(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "r1"})
        for path in ("permission", "end", "interrupt", "takeover"):
            with self.assertRaises(RunnerError, msg=path):
                self.as_mestra(path, {"decision": "allow"})
        self.assertEqual(self.app.runner.calls, [], "nada chegou à sessão")
        refused = [r for r in self.app.mestra.history() if not r["ok"]]
        self.assertEqual(len(refused), 4, "recusas também vão para o registro")

    def test_first_prompt_of_a_new_session_follows_the_reply_rules(self):
        m = self.app.mestra
        with self.assertRaises(mestramod.Refused):
            m.check("create", None, {"name": "x", "prompt": "!rm -rf ~/algo"}, "")
        self.assertEqual(m.check("create", None, {"name": "x", "prompt": "comece pelo plano"}, "")["prompt"],
                         "[Mestra] comece pelo plano")
        self.assertEqual(m.check("create", None, {"name": "x", "prompt": "/engineer:start abc123"}, "")["prompt"],
                         "/engineer:start abc123")
        self.assertEqual(m.check("create", None, {"name": "x"}, ""), {"name": "x"}, "sem primeiro pedido segue igual")

    def test_bringing_a_terminal_session_is_the_maestros(self):
        s = self.app.store.get_session(SID); s.update(readonly=True, slot=None); self.app.store.put_session(s)
        with self.assertRaises(RunnerError):
            self.as_mestra("restart", {})
        self.assertEqual(self.app.runner.calls, [])
        self.assertFalse(self.app.mestra.history()[-1]["ok"])

    def test_bang_and_unlisted_slash_commands_are_refused(self):
        for text in ("! gh pr merge 1", "/exit", "/permissions", "/model opus"):
            with self.assertRaises(RunnerError, msg=text):
                self.as_mestra("reply", {"text": text})
        self.as_mestra("reply", {"text": "/engineer:pre-pr"})
        self.assertEqual(self.typed(), ["/engineer:pre-pr"], "comando da lista vai sem assinatura (não daria para assinar)")

    def test_question_free_text_is_signed(self):
        self.put(st.WAITING_QUESTION, {"kind": "question", "tool_input": Q})
        self.as_mestra("answer", {"option": "other", "text": "Origem primeiro"})
        self.assertEqual(self.typed(), ["[Mestra] Origem primeiro"])

    def test_hands_off_after_maestro_touches(self):
        self.as_maestro("reply", {"text": "eu mesmo respondo"})
        with self.assertRaises(RunnerError) as cm:
            self.as_mestra("reply", {"text": "pode seguir"})
        self.assertIn("maestro mexeu", str(cm.exception))
        s = self.app.mestra._sess(SID); s["touched"] -= mestramod.HANDS_OFF_S + 1
        self.as_mestra("reply", {"text": "pode seguir"})

    def test_no_progress_blocks_until_maestro_answers(self):
        # o laço da prévia: a sessão repete o pedido; a 3ª resposta é recusada e a sessão volta ao maestro
        self.as_mestra("reply", {"text": "pode seguir"})
        self.as_mestra("reply", {"text": "pode seguir, o plano está aprovado"})
        with self.assertRaises(RunnerError) as cm:
            self.as_mestra("reply", {"text": "pode seguir!"})
        self.assertIn("sem progresso", str(cm.exception))
        self.assertTrue(self.app.mestra.view_sessions()[SID]["blocked"])
        with self.assertRaises(RunnerError):
            self.as_mestra("reply", {"text": "outra coisa"})
        self.as_maestro("reply", {"text": "resolvi"})
        self.assertFalse(self.app.mestra.view_sessions()[SID]["blocked"], "o maestro respondeu: volta para a Mestra")

    def test_progress_resets_the_repeat_count(self):
        for i in range(5):
            self.app.card = {"title": "x", "last_answer": {"text": f"Fase {i} pronta, sigo para a {i + 1}?"}}
            self.as_mestra("reply", {"text": "pode seguir"})
        self.assertFalse(self.app.mestra.view_sessions()[SID]["blocked"])

    def test_hourly_cap(self):
        for i in range(mestramod.RATE_MAX):
            self.app.card = {"title": "x", "last_answer": {"text": f"etapa {i} completamente diferente {i * 7}"}}
            self.as_mestra("reply", {"text": f"ok {i}"})
        self.app.card = {"title": "x", "last_answer": {"text": "mais uma etapa nova"}}
        with self.assertRaises(RunnerError) as cm:
            self.as_mestra("reply", {"text": "ok"})
        self.assertIn("1 hora", str(cm.exception))

    def test_pause_refuses_everything(self):
        self.app.mestra.set_paused(True)
        with self.assertRaises(RunnerError) as cm:
            self.as_mestra("reply", {"text": "pode seguir"})
        self.assertIn("pausada", str(cm.exception))
        self.app.mestra.set_paused(False)
        self.as_mestra("reply", {"text": "pode seguir"})

    def test_ask_mestra_button_hands_the_session_over(self):
        # botão do cartão: o maestro mexeu (janela "sua vez") e pede à Mestra; ela recebe o pedido e pode agir
        m = st.new_session("mmmm1111-2222-3333-4444-555566667777"); m.update(state=st.WAITING_REPLY, slot="mestra", readonly=False)
        self.app.store.put_session(m)
        self.as_maestro("reply", {"text": "eu mexi"})
        self.app.runner.calls.clear()
        actions.dispatch(self.app, f"/api/sessions/{SID}/askmestra", {"mode": "analyze", "note": "olhe o CHANGELOG"}, "maestro")
        self.assertEqual(self.app.runner.calls[0][1], "mestra")
        self.assertIn("Analise a sessão lab", self.app.runner.calls[0][2])
        self.assertIn("olhe o CHANGELOG", self.app.runner.calls[0][2])
        self.as_mestra("reply", {"text": "pode seguir"})  # a janela "sua vez" saiu
        with self.assertRaises(RunnerError):
            actions.dispatch(self.app, f"/api/sessions/{SID}/askmestra", {"mode": "x"}, "maestro")
        with self.assertRaises(RunnerError):
            self.as_mestra("askmestra", {"mode": "resolve"})

    def test_card_request_shows_in_progress_until_delivered(self):
        m = st.new_session("mmmm2222-2222-3333-4444-555566667777"); m.update(state=st.WAITING_REPLY, slot="mestra", readonly=False)
        self.app.store.put_session(m)
        actions.dispatch(self.app, f"/api/sessions/{SID}/askmestra", {"mode": "summarize"}, "maestro")
        self.assertIn("report lab --mode resumo", self.app.runner.calls[-1][2], "o pedido diz como entregar")
        self.assertEqual(self.app.mestra.view_sessions()[SID]["ask"]["mode"], "summarize")
        self.as_mestra("report", {"mode": "resumo", "text": "- objetivo: X\n- falta: Y"})
        v = self.app.mestra.view_sessions()[SID]
        self.assertIsNone(v["ask"], "entregou: some o 'Mestra resumindo…'")
        self.assertEqual(v["report"]["mode"], "resumo")
        with self.assertRaises(RunnerError):
            self.as_maestro("report", {"text": "o maestro não deixa nota em nome dela"})
        for mode in ("analyze", "resolve", "finalize", "unblock"):
            actions.dispatch(self.app, f"/api/sessions/{SID}/askmestra", {"mode": mode}, "maestro")
            self.assertEqual(self.app.mestra.view_sessions()[SID]["ask"]["mode"], mode)

    def test_ledger_records_escalation_decision_routine_and_correction(self):
        import ledger as lg
        self.app.ledger = lg.Ledger(Path(self.tmp.name))
        self.app.card = {"title": "Relatórios", "wait_kind": {"label": "Decisão"}, "last_answer": {"text": "Q?"}}
        self.as_mestra("escalate", {"summary": "Onde vai o PR?", "options": ["Origem (o padrão)", "Upstream"], "recommend": 0, "why": "w"})
        self.as_maestro("reply", {"text": "Upstream"})  # discordou
        self.as_mestra("escalate", {"summary": "Segue?", "options": ["Pode seguir", "Segura"], "recommend": 1})
        self.as_maestro("reply", {"text": "pode seguir"})  # rotina perdida, e discordou
        s = self.app.mestra._sess(SID); s["touched"] = None
        self.as_mestra("reply", {"text": "pode seguir"})
        m = st.new_session("mmmm3333-2222-3333-4444-555566667777"); m.update(state=st.WAITING_REPLY, slot="mestra", readonly=False)
        self.app.store.put_session(m)
        self.app.card = {"title": "Mestra", "slot": "mestra"}
        actions.dispatch(self.app, "/api/sessions/mmmm3333-2222-3333-4444-555566667777/reply", {"text": "PRs sobem um por vez"}, "maestro")
        sm = self.app.ledger.summary()
        self.assertEqual((sm["escalations"], sm["decisions"], sm["routine"]), (2, 2, 1))
        self.assertEqual((sm["agreement"]["agreed"], sm["agreement"]["judged"]), (0, 2))
        self.assertEqual([x["chosen"] for x in sm["missed_routine"]], ["pode seguir"])
        self.assertEqual([c["text"] for c in sm["corrections"]], ["PRs sobem um por vez"])
        self.assertEqual(lg.match_option(["Azul (o padrão)", "Verde"], "Azul"), 0)

    def test_escalation_is_resolved_when_maestro_acts(self):
        status, esc = self.as_mestra("escalate", {"summary": "Onde vai o PR?", "options": ["Origem", "Upstream"],
                                                  "recommend": 0, "why": "vale já"})
        self.assertEqual((esc["recommend"], esc["options"]), (0, ["Origem", "Upstream"]))
        self.assertEqual(len(self.app.mestra.escalations()), 1)
        with self.assertRaises(RunnerError):
            self.as_maestro("escalate", {"summary": "x"})
        self.as_maestro("reply", {"text": "vai no Origem"})
        self.assertEqual(self.app.mestra.escalations(), [])

    def test_long_escalation_option_is_kept_whole(self):
        # medido em 2026-11-29: a opção clicada saiu cortada em 200 caracteres e o item (c) não chegou à sessão
        longa = "Aprovar com ajustes: (a) " + "x" * 260 + "; (c) abrir card no ClickUp para M1/M2"
        status, esc = self.as_mestra("escalate", {"summary": "s", "options": [longa, "Segura"], "recommend": 0})
        self.assertEqual(esc["options"][0], longa)

    def test_task_proposals(self):
        p = self.app.mestra.propose_task("86b7abc", "Exportar relatórios em CSV", "https://app.clickup.com/t/86b7abc", "prazo sexta")
        self.assertEqual([x["id"] for x in self.app.mestra.proposals()], [p["id"]])
        with self.assertRaises(mestramod.Refused):
            self.app.mestra.propose_task("86b7abc", "de novo", "", "")
        self.app.mestra.close_proposal(p["id"], "dismissed")
        self.assertEqual(self.app.mestra.proposals(), [])

    def test_state_survives_restart(self):
        self.as_mestra("reply", {"text": "pode seguir"})
        self.app.mestra.set_paused(True)
        again = mestramod.Mestra(Path(self.tmp.name))
        self.assertTrue(again.paused)
        self.assertIn(SID, again.view_sessions())
        self.assertEqual((Path(self.tmp.name) / "mestra.json").stat().st_mode & 0o777, 0o600)


if __name__ == "__main__":
    unittest.main()
