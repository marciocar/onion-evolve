"""Ações de permissão e pergunta, com um app mínimo e um runner falso."""
import json
import tempfile
import time
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import actions
import state as st
from runner import RunnerError
from store import Store

SID = "aaaa1111-2222-3333-4444-555566667777"


class FakeRunner:
    def __init__(self): self.calls = []
    def press(self, slot, key): self.calls.append(("press", slot, key))
    def type_text(self, slot, text): self.calls.append(("type", slot, text))
    def interrupt(self, slot): self.calls.append(("esc", slot))


class MiniApp:
    def __init__(self, d):
        self.state_dir = Path(d); self.store = Store(self.state_dir); self.runner = FakeRunner()
    def update_session(self, sid, fn):
        s = self.store.get_session(sid); fn(s); self.store.put_session(s); return s


def session(state, pending, slot="lab", readonly=False):
    s = st.new_session(SID)
    s.update(state=state, pending=pending, slot=slot, readonly=readonly, state_since=1)
    return s


Q = {"questions": [{"question": "Cor?", "options": [{"label": "Azul"}, {"label": "Verde"}, {"label": "Roxo"}]}]}


class ActionsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.app = MiniApp(self.tmp.name)

    def tearDown(self):
        self.app.store.close(); self.tmp.cleanup()

    def put(self, s):
        self.app.store.put_session(s)

    def post(self, path, body):
        return actions.dispatch(self.app, f"/api/sessions/{SID}/{path}", body)

    def test_allow_via_hook_writes_response_and_marks_answered(self):
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "a" * 32}))
        status, _ = self.post("permission", {"decision": "allow"})
        self.assertEqual(status, 202)
        resp = self.app.state_dir / "responses" / ("a" * 32 + ".json")
        self.assertEqual(json.loads(resp.read_text()), {"behavior": "allow"})
        self.assertEqual(resp.stat().st_mode & 0o777, 0o600)
        self.assertTrue(self.app.store.get_session(SID)["pending"]["answered"])
        with self.assertRaises(RunnerError):
            self.post("permission", {"decision": "allow"})

    def test_permission_works_for_readonly_session_via_hook(self):
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "b" * 32}, slot=None, readonly=True))
        self.assertEqual(self.post("permission", {"decision": "deny", "message": "não"})[1]["instructed"], False)
        self.assertEqual(self.app.runner.calls, [], "sem tmux: nem Esc nem texto")

    def test_deny_with_instruction_interrupts_then_types(self):
        old = actions.INSTRUCT_DELAYS
        actions.INSTRUCT_DELAYS = (0.05, 0.05)
        self.addCleanup(setattr, actions, "INSTRUCT_DELAYS", old)
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "c" * 32}))
        status, out = self.post("permission", {"decision": "deny", "message": "rode só o SELECT"})
        self.assertTrue(out["instructed"])
        resp = json.loads((self.app.state_dir / "responses" / ("c" * 32 + ".json")).read_text())
        self.assertEqual(resp, {"behavior": "deny", "message": "rode só o SELECT"})
        end = time.time() + 5
        while len(self.app.runner.calls) < 2 and time.time() < end:
            time.sleep(0.1)
        self.assertEqual(self.app.runner.calls, [("esc", "lab"), ("type", "lab", "rode só o SELECT")])

    def test_permission_without_hook_uses_keys(self):
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": None}))
        self.post("permission", {"decision": "allow"})
        self.assertEqual(self.app.runner.calls, [("press", "lab", "1")])

    def test_permission_errors(self):
        self.put(session(st.WAITING_REPLY, None))
        with self.assertRaises(RunnerError):
            self.post("permission", {"decision": "allow"})
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "../../etc"}))
        with self.assertRaises(RunnerError):
            self.post("permission", {"decision": "allow"})
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "d" * 32}))
        with self.assertRaises(RunnerError):
            self.post("permission", {"decision": "talvez"})

    def test_answer_option_and_other(self):
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": Q}))
        self.post("answer", {"option": 1})
        self.assertEqual(self.app.runner.calls, [("press", "lab", "2")])
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": Q}))
        self.app.runner.calls.clear()
        self.post("answer", {"option": "other", "text": "Laranja"})
        self.assertEqual(self.app.runner.calls, [("press", "lab", "4"), ("type", "lab", "Laranja")])

    def test_typed_reply_during_question_becomes_other_answer(self):
        # o maestro digitou na caixa e deu Enter com a pergunta aberta; antes a caixa recusava
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": Q}))
        self.post("reply", {"text": "o que o repo do onion tem a ver?"})
        self.assertEqual(self.app.runner.calls, [("press", "lab", "4"), ("type", "lab", "o que o repo do onion tem a ver?")])
        self.assertTrue(self.app.store.get_session(SID)["pending"]["answered"])

    def test_typed_reply_during_permission_points_to_deny_and_instruct(self):
        self.put(session(st.WAITING_PERMISSION, {"kind": "permission", "request_id": "r1"}))
        with self.assertRaises(RunnerError) as cm:
            self.post("reply", {"text": "não faça isso"})
        self.assertIn("Negar e instruir", str(cm.exception))
        self.assertEqual(self.app.runner.calls, [])

    def test_multi_part_question_follows_the_measured_keys(self):
        # medido no laboratório (2026-11-28): número escolhe e avança; múltipla: números marcam, → avança; "1" envia
        actions.KEY_PAUSE_S, old = 0, actions.KEY_PAUSE_S
        self.addCleanup(setattr, actions, "KEY_PAUSE_S", old)
        two = {"questions": [Q["questions"][0],
                             {"question": "Extras?", "multiSelect": True, "options": [{"label": "Borda"}, {"label": "Sombra"}, {"label": "Ícone"}]}]}
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": two}))
        self.post("answer", {"answers": [{"option": 1}, {"options": [2, 0]}]})
        self.assertEqual(self.app.runner.calls, [("press", "lab", "2"), ("press", "lab", "1"), ("press", "lab", "3"),
                                                 ("press", "lab", "Right"), ("press", "lab", "1")])
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": two}))
        self.app.runner.calls.clear()
        self.post("answer", {"answers": [{"text": "Roxo escuro"}, {"options": [1]}]})
        self.assertEqual(self.app.runner.calls[:2], [("press", "lab", "4"), ("type", "lab", "Roxo escuro")])
        self.assertEqual(self.app.runner.calls[-1], ("press", "lab", "1"))

    def test_multi_part_refuses_incomplete_or_text_in_multiselect(self):
        two = {"questions": [Q["questions"][0], {"question": "Extras?", "multiSelect": True, "options": [{"label": "A"}]}]}
        for bad in ([{"option": 0}], [{"option": 0}, {"options": []}], [{"option": 0}, {"text": "livre"}], [{"option": 9}, {"options": [0]}]):
            self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": two}))
            with self.assertRaises(RunnerError, msg=bad):
                self.post("answer", {"answers": bad})
        self.assertEqual(self.app.runner.calls, [], "nada digitado se a resposta está incompleta")

    def test_answer_rejects_bad_option_multi_and_readonly(self):
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": Q}))
        for bad in ({"option": 3}, {"option": -1}, {"option": "x"}, {"option": "other"}):
            with self.assertRaises(RunnerError, msg=bad):
                self.post("answer", bad)
        multi = {"questions": [Q["questions"][0], Q["questions"][0]]}
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": multi}))
        with self.assertRaises(RunnerError):
            self.post("answer", {"option": 0})
        self.put(session(st.WAITING_QUESTION, {"kind": "question", "tool_input": Q}, slot=None, readonly=True))
        with self.assertRaises(RunnerError):
            self.post("answer", {"option": 0})
        self.assertEqual(self.app.runner.calls, [])


if __name__ == "__main__":
    unittest.main()
