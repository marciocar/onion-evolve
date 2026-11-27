import unittest

from _support import PODIUM_DIR  # noqa: F401
import state as st

SID = "s1"


def rec(event, ts, slot="auth", **data):
    return {"v": 1, "event": event, "ts": ts, "slot": slot, "data": {"session_id": SID, **data}}


def run(records, s=None):
    effects = []
    for r in records:
        s, eff = st.apply(s, r)
        effects.extend(eff)
    return s, effects


class StateTest(unittest.TestCase):
    def test_normal_turn_enters_queue_after_debounce(self):
        s, _ = run([
            rec("SessionStart", 1, source="startup", transcript_path="/t.jsonl", cwd="/repo"),
            rec("UserPromptSubmit", 2, prompt="oi"),
            rec("PreToolUse", 3, tool_name="Bash", tool_use_id="t1", tool_input={"command": "ls"}),
            rec("PostToolUse", 4, tool_name="Bash", tool_use_id="t1"),
            rec("Stop", 5, last_assistant_message="Feito.", stop_hook_active=False),
        ])
        self.assertEqual(s["state"], st.WORKING)
        self.assertFalse(s["readonly"])
        s2, eff = st.tick(s, 6)
        self.assertIs(s2, s, "antes do debounce nada muda")
        self.assertEqual(eff, [])
        s3, eff = st.tick(s, 8.1)
        self.assertEqual(s3["state"], st.WAITING_REPLY)
        self.assertEqual(s3["state_since"], 5, "a espera conta desde o Stop")
        self.assertIn(("focus_out", "auth"), eff)
        self.assertEqual(s3["last_assistant_message"], "Feito.")

    def test_forced_returno_by_stop_hook(self):
        # Stop → hook força re-turno (exit 2) → ferramenta → Stop final com stop_hook_active=true.
        s, _ = run([
            rec("UserPromptSubmit", 1),
            rec("Stop", 2, stop_hook_active=False),
            rec("PreToolUse", 3, tool_name="Read", tool_use_id="t1", tool_input={}),
            rec("PostToolUse", 3.5, tool_name="Read", tool_use_id="t1"),
            rec("Stop", 4, stop_hook_active=True, last_assistant_message="Corrigido."),
        ])
        s, _ = st.tick(s, 10)
        self.assertEqual(s["state"], st.WAITING_REPLY)
        self.assertEqual(s["state_since"], 4)

    def test_returno_with_text_only_keeps_latest_stop(self):
        s, _ = run([rec("UserPromptSubmit", 1), rec("Stop", 2), rec("Stop", 4.5)])
        s2, _ = st.tick(s, 6)
        self.assertEqual(s2["state"], st.WORKING, "4.5 + 3 > 6: ainda no debounce")
        s3, _ = st.tick(s, 7.6)
        self.assertEqual(s3["state"], st.WAITING_REPLY)

    def test_event_after_stop_cancels_candidate(self):
        s, _ = run([rec("UserPromptSubmit", 1), rec("Stop", 2),
                    rec("PreToolUse", 3, tool_name="Bash", tool_use_id="t2", tool_input={})])
        s, _ = st.tick(s, 100)
        self.assertEqual(s["state"], st.WORKING)

    def test_permission_approved_in_tmux(self):
        s, _ = run([
            rec("UserPromptSubmit", 1),
            rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={"command": "date"}),
            rec("PermissionRequest", 2.1, tool_name="Bash", tool_input={"command": "date"}),
        ])
        self.assertEqual(s["state"], st.WAITING_PERMISSION)
        self.assertEqual(s["pending"]["tool_use_id"], "t1", "casado pelo PreToolUse")
        s, _ = st.apply(s, rec("Notification", 11, notification_type="permission_prompt"))
        self.assertEqual(s["pending"]["since"], 2.1, "notificação não reinicia a espera")
        s, _ = st.apply(s, rec("PostToolUse", 12, tool_name="Bash", tool_use_id="t1"))
        self.assertEqual(s["state"], st.WORKING)
        self.assertIsNone(s["pending"])

    def test_permission_denied_then_stop(self):
        s, _ = run([
            rec("UserPromptSubmit", 1),
            rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={"command": "rm x"}),
            rec("PermissionRequest", 2.1, tool_name="Bash", tool_input={"command": "rm x"}),
            rec("Stop", 5),
        ])
        self.assertIsNone(s["pending"])
        s, _ = st.tick(s, 9)
        self.assertEqual(s["state"], st.WAITING_REPLY)

    def test_parallel_tool_keeps_waiting(self):
        s, _ = run([
            rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={"command": "a"}),
            rec("PermissionRequest", 2.1, tool_name="Bash", tool_input={"command": "a"}),
            rec("PreToolUse", 2.2, tool_name="Read", tool_use_id="t2", tool_input={}),
            rec("PostToolUse", 2.3, tool_name="Read", tool_use_id="t2"),
        ])
        self.assertEqual(s["state"], st.WAITING_PERMISSION)
        self.assertEqual(s["pending"]["tool_use_id"], "t1")

    def test_question_flow(self):
        q = {"questions": [{"question": "Cor?", "options": [{"label": "Azul"}, {"label": "Verde"}]}]}
        s, _ = run([
            rec("UserPromptSubmit", 1),
            rec("PreToolUse", 2, tool_name="AskUserQuestion", tool_use_id="q1", tool_input=q),
            rec("PermissionRequest", 2.2, tool_name="AskUserQuestion", tool_input=q),
        ])
        self.assertEqual(s["state"], st.WAITING_QUESTION)
        self.assertEqual(s["pending"]["kind"], "question")
        self.assertEqual(s["pending"]["since"], 2, "espera desde o PreToolUse")
        self.assertEqual(s["state_since"], 2)
        s, _ = st.apply(s, rec("PostToolUse", 9, tool_name="AskUserQuestion", tool_use_id="q1"))
        self.assertEqual(s["state"], st.WORKING)

    def test_permission_notification_without_request(self):
        s, _ = run([rec("UserPromptSubmit", 1), rec("Notification", 5, notification_type="permission_prompt",
                                                       message="Claude needs your permission")])
        self.assertEqual(s["state"], st.WAITING_PERMISSION)
        self.assertIsNone(s["pending"]["tool_name"])

    def test_idle_prompt_reinforces_waiting(self):
        s, eff = run([rec("SessionStart", 1), rec("Notification", 30, notification_type="idle_prompt")])
        self.assertEqual(s["state"], st.WAITING_REPLY)
        self.assertIn(("focus_out", "auth"), eff)

    def test_user_prompt_leaves_queue_and_clears_reply(self):
        s, _ = run([rec("UserPromptSubmit", 1), rec("Stop", 2)])
        s, _ = st.tick(s, 9)
        s["pending_reply_ts"] = 10
        s, _ = st.apply(s, rec("UserPromptSubmit", 11))
        self.assertEqual(s["state"], st.WORKING)
        self.assertIsNone(s["pending_reply_ts"])

    def test_idle_after_start_or_resume_enters_queue(self):
        s, _ = run([rec("SessionStart", 1, source="resume")])
        self.assertEqual(s["state"], st.STARTING)
        s, eff = st.tick(s, 4.5)
        self.assertEqual(s["state"], st.WAITING_REPLY)
        s, _ = run([rec("SessionStart", 1, source="startup"), rec("UserPromptSubmit", 2.5, prompt="x")])
        s, _ = st.tick(s, 10)
        self.assertEqual(s["state"], st.WORKING, "prompt inicial antes do debounce cancela")

    def test_interrupt_without_stop_enters_queue_after_debounce(self):
        # Medido: Esc num Bash longo não gera PostToolUse nem Stop; o último evento é o PreToolUse.
        s, _ = run([rec("UserPromptSubmit", 1),
                    rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={"command": "sleep 30"})])
        s = st.interrupted(s, 10)
        self.assertEqual(s["stop_candidate_ts"], 10)
        self.assertEqual(st.tick(s, 12)[0]["state"], st.WORKING, "ainda no debounce")
        self.assertEqual(st.tick(s, 13.1)[0]["state"], st.WAITING_REPLY)
        s2, _ = st.apply(s, rec("PreToolUse", 11, tool_name="Read", tool_use_id="t2", tool_input={}))
        self.assertEqual(st.tick(s2, 20)[0]["state"], st.WORKING, "atividade depois do Esc devolve para trabalhando")

    def test_interrupt_on_permission_menu_clears_pending(self):
        s, _ = run([rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={"command": "rm x"}),
                    rec("PermissionRequest", 2.1, tool_name="Bash", tool_input={"command": "rm x"})])
        s = st.interrupted(s, 5)
        self.assertIsNone(s["pending"])
        self.assertEqual(st.tick(s, 9)[0]["state"], st.WAITING_REPLY)
        ended, _ = run([rec("SessionEnd", 1)])
        self.assertIs(st.interrupted(ended, 5), ended)

    def test_current_tool_tracks_what_is_running(self):
        s, _ = run([rec("UserPromptSubmit", 1),
                    rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={"command": "pnpm test\n--watch"})])
        self.assertEqual(s["current_tool"], {"name": "Bash", "since": 2, "summary": "pnpm test"})
        s, _ = st.apply(s, rec("PostToolUse", 9, tool_name="Bash", tool_use_id="t1"))
        self.assertIsNone(s["current_tool"])
        s, _ = st.apply(s, rec("PreToolUse", 10, tool_name="Edit", tool_use_id="t2", tool_input={"file_path": "/a/b/c/d.ts"}))
        self.assertEqual(s["current_tool"]["summary"], "c/d.ts")
        s, _ = st.apply(s, rec("Stop", 11))
        self.assertIsNone(s["current_tool"])
        self.assertEqual(st.tool_summary("X", {"_truncated": True}), "")

    def test_parked_until_maestro_interacts(self):
        s, _ = run([rec("UserPromptSubmit", 1), rec("Stop", 2)])
        s["parked"], s["parked_at"] = True, 3
        s, _ = st.tick(s, 9)
        self.assertEqual((s["state"], s["parked"]), (st.WAITING_REPLY, True), "estacionada continua estacionada")
        s, _ = st.apply(s, rec("Notification", 40, notification_type="idle_prompt"))
        self.assertTrue(s["parked"])
        s, _ = st.apply(s, rec("UserPromptSubmit", 50))
        self.assertEqual((s["parked"], s["parked_at"]), (False, None))

    def test_parked_session_asking_permission_or_question_comes_back(self):
        q = {"questions": [{"question": "Cor?"}]}
        cases = [
            [rec("PreToolUse", 5, tool_name="Bash", tool_use_id="t1", tool_input={"command": "rm x"}),
             rec("PermissionRequest", 5.1, tool_name="Bash", tool_input={"command": "rm x"})],
            [rec("Notification", 5, notification_type="permission_prompt")],
            [rec("PreToolUse", 5, tool_name="AskUserQuestion", tool_use_id="q1", tool_input=q)],
        ]
        for evs in cases:
            s, _ = run([rec("UserPromptSubmit", 1)])
            s["parked"], s["parked_at"] = True, 2
            s, _ = run(evs, s)
            self.assertIn(s["state"], (st.WAITING_PERMISSION, st.WAITING_QUESTION))
            self.assertFalse(s["parked"], evs[-1]["event"])
        s, _ = run([rec("UserPromptSubmit", 1), rec("Stop", 2)])
        s["parked"] = True
        s, _ = st.tick(s, 9)
        self.assertTrue(s["parked"], "fim de turno comum continua estacionado")

    def test_end_of_a_stale_copy_does_not_end_the_session(self):
        s, _ = run([rec("SessionStart", 1, slot="tag-2", source="resume")])
        s, _ = st.apply(s, rec("SessionEnd", 5, slot="tag", reason="other"))
        self.assertNotEqual(s["state"], st.ENDED, "fim da cópia antiga")
        s, _ = st.apply(s, rec("SessionEnd", 6, slot="tag-2", reason="other"))
        self.assertEqual(s["state"], st.ENDED)

    def test_session_end(self):
        s, _ = run([rec("SessionStart", 1), rec("SessionEnd", 2, reason="prompt_input_exit")])
        self.assertEqual(s["state"], st.ENDED)
        self.assertEqual(s["ended_reason"], "prompt_input_exit")
        s, _ = st.tick(s, 99)
        self.assertEqual(s["state"], st.ENDED)

    def test_without_slot_is_readonly_and_no_focus_effect(self):
        s, _ = run([rec("UserPromptSubmit", 1, slot=None), rec("Stop", 2, slot=None)])
        self.assertTrue(s["readonly"])
        s, eff = st.tick(s, 9)
        self.assertEqual(s["state"], st.WAITING_REPLY)
        self.assertNotIn("focus_out", [e[0] for e in eff])

    def test_mid_session_first_event_creates_session(self):
        s, _ = run([rec("Stop", 5)])
        self.assertEqual(s["session_id"], SID)
        s, _ = st.tick(s, 9)
        self.assertEqual(s["state"], st.WAITING_REPLY)

    def test_apply_does_not_mutate_input(self):
        s, _ = run([rec("UserPromptSubmit", 1)])
        snapshot = repr(s)
        st.apply(s, rec("Stop", 2))
        self.assertEqual(repr(s), snapshot)

    def test_late_permission_notice_after_answer_is_ignored(self):
        # Medido em 2026-11-27: pergunta respondida em ~3 s, aviso de permissão chegou depois.
        q = {"questions": [{"question": "Cor?"}]}
        s, _ = run([
            rec("UserPromptSubmit", 1),
            rec("PreToolUse", 2, tool_name="AskUserQuestion", tool_use_id="q1", tool_input=q),
            rec("PermissionRequest", 2.1, tool_name="AskUserQuestion", tool_input=q),
            rec("PostToolUse", 5, tool_name="AskUserQuestion", tool_use_id="q1"),
            rec("Notification", 7.4, notification_type="permission_prompt"),
        ])
        self.assertEqual(s["state"], st.WORKING)
        self.assertIsNone(s["pending"])

    def test_permission_notice_long_after_resolution_still_counts(self):
        s, _ = run([
            rec("PreToolUse", 2, tool_name="Bash", tool_use_id="t1", tool_input={}),
            rec("PermissionRequest", 2.1, tool_name="Bash", tool_input={}),
            rec("PostToolUse", 3, tool_name="Bash", tool_use_id="t1"),
            rec("Notification", 60, notification_type="permission_prompt"),
        ])
        self.assertEqual(s["state"], st.WAITING_PERMISSION)

    def test_late_idle_notice_after_user_reply_is_ignored(self):
        s, _ = run([rec("UserPromptSubmit", 1), rec("Stop", 2)])
        s, _ = st.tick(s, 6)
        s, _ = run([rec("UserPromptSubmit", 20), rec("Notification", 29, notification_type="idle_prompt")], s)
        self.assertEqual(s["state"], st.WORKING)


if __name__ == "__main__":
    unittest.main()
