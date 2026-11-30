import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import card
import gitinfo
import worklog
from transcript import TranscriptReader

CONTEXT_FORMS = {
    "url": "# Migrar auth\n\n**Task ClickUp:** [86ag7zqxz](https://app.clickup.com/t/86ag7zqxz)\n",
    "plain": "# Disputas\n\nTask: wdqp10tqdt\nBranch: feature/disputes · Worktree: /tmp/x\n",
    "bold": "# Outra\n\n**Task ID**: 86af1egak\n",
}


def git(cwd, *args):
    subprocess.run(["git", "-C", str(cwd), *args], check=True, capture_output=True)


class WorklogTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def mk(self, slug, context=None, plan=None, task_id=None):
        d = self.repo / ".claude" / "sessions" / slug
        d.mkdir(parents=True)
        if context:
            (d / "context.md").write_text(context)
        if plan:
            (d / "plan.md").write_text(plan)
        if task_id:
            (d / "task-id.txt").write_text(task_id)

    def test_clickup_forms(self):
        self.mk("a", CONTEXT_FORMS["url"])
        self.mk("b", CONTEXT_FORMS["plain"])
        self.mk("c", CONTEXT_FORMS["bold"])
        self.mk("d", "# Sem id\n", task_id="86abcdefg\n")
        self.mk("e", "# Smoke\nClickUp: wdqp10tc77 (subtasks: wdqp10tc78)\n"
                     "Worktree: /home/x/meurepo-smoke · branch feature/smoke-multi (de origin/master a59)\n")
        self.assertEqual(worklog.read(self.repo, "a")["clickup"]["id"], "86ag7zqxz")
        b = worklog.read(self.repo, "b")
        self.assertEqual(b["clickup"]["url"], "https://app.clickup.com/t/wdqp10tqdt")
        self.assertEqual(b["branch"], "feature/disputes")
        self.assertEqual(b["worktree"], "/tmp/x")
        self.assertEqual(worklog.read(self.repo, "c")["clickup"]["id"], "86af1egak")
        self.assertEqual(worklog.read(self.repo, "d")["clickup"]["id"], "86abcdefg")
        self.assertEqual(b["title"], "Disputas")
        e = worklog.read(self.repo, "e")
        self.assertEqual(e["clickup"]["id"], "wdqp10tc77")
        self.assertEqual(e["branch"], "feature/smoke-multi")
        self.assertEqual(e["worktree"], "/home/x/meurepo-smoke")

    def test_pasted_tag_is_stripped_from_prompts(self):
        c = card.build({"session_id": "s", "state": "working"}, None, None)
        self.assertIsNone(c["first_prompt"])
        self.assertEqual(card._prompt({"text": '<pasted_content id="1c9c">\nOi time\n</pasted_content>', "ts": 1})["text"],
                         "Oi time")

    def test_clickup_id_in_the_middle_of_a_sentence(self):
        cases = {
            "f": ("# A\n- **ClickUp:** épico `wdqp10kg3c` — subtasks `kg3d`..`kg3j`\n", "wdqp10kg3c"),
            "g": ("# B\n- Task: [bullmq] Job que passa do teto entala a fila (wdqp10m1gt)\n", "wdqp10m1gt"),
            "h": ("# C\nTask pai wdqp10prb2. A subtask 8 ainda não foi criada no ClickUp.\n", "wdqp10prb2"),
            "i": ("# D\n- **Task ClickUp**: ⚠️ ainda não existe. Criar antes do PR.\n", None),
            "j": ("# E\n**Task ClickUp**: a criar (frente de CI)\nBase master a59ee3572\n", None),
            "k": ("# F\nTask: ver o arquivo fix1234.ts e o módulo a1b2c3d/x\n", None),
            "l": ("# G\n✅ Em produção — PR #1701 (merge 44e4682); task done.\n", None),
            "m": ("# H\nTask: PENDENTE de criação\n", None),
            "n": ("# I\nTask: 86a1b2c3d\n", "86a1b2c3d"),
        }
        for slug, (ctx, expected) in cases.items():
            self.mk(slug, ctx)
            got = (worklog.read(self.repo, slug)["clickup"] or {}).get("id")
            self.assertEqual(got, expected, slug)

    def test_plan_current_item(self):
        self.mk("p", "# T\n", plan="- [x] modelo\n- [~] rotas\n- [ ] testes\n")
        self.assertEqual(worklog.read(self.repo, "p")["current"], {"text": "rotas", "done": 1, "total": 3})
        self.mk("q", "# T\n", plan="## FASE 1 [DONE]\n## FASE 2 [ACTIVE] — API\n")
        self.assertEqual(worklog.read(self.repo, "q")["current"]["text"], "FASE 2 — API")

    def test_missing_worklog(self):
        self.assertIsNone(worklog.read(self.repo, "nope"))


class CardTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.repo = base / "repo"
        self.wt = base / "repo-feat"
        self.repo.mkdir()
        git(self.repo, "init", "-q", "-b", "master")
        git(self.repo, "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-q", "--allow-empty", "-m", "i")
        git(self.repo, "worktree", "add", "-q", "-b", "feature/x", str(self.wt))
        (self.wt / "a.py").write_text("x = 1\n")
        gitinfo._cache.clear()
        gitinfo._toplevel_cache.clear()
        d = self.repo / ".claude" / "sessions" / "feat-x"
        d.mkdir(parents=True)
        (d / "context.md").write_text(f"# Feature X\n\nTask: abcdefg12\nWorktree: {self.wt}\n")
        (d / "plan.md").write_text("- [x] a\n- [ ] b\n")
        self.tpath = base / "t.jsonl"
        rows = [
            {"type": "user", "timestamp": "2026-11-27T10:00:01Z", "message": {"content": "faça X"}},
            {"type": "assistant", "timestamp": "2026-11-27T10:00:02Z", "message": {"content": [
                {"type": "tool_use", "id": "1", "name": "Read", "input": {"file_path": f"{self.repo}/.claude/sessions/feat-x/plan.md"}},
                {"type": "tool_use", "id": "2", "name": "Write", "input": {"file_path": str(self.wt / "a.py")}},
                {"type": "text", "text": "Feito X."}]}},
        ]
        self.tpath.write_text("".join(json.dumps(r) + "\n" for r in rows))

    def tearDown(self):
        self.tmp.cleanup()

    def test_card_joins_everything(self):
        r = TranscriptReader(self.tpath)
        r.refresh()
        sess = {"session_id": "s1", "slot": "x", "state": "waiting_reply", "state_since": 100.0,
                "cwd": str(self.repo), "readonly": False, "pending": None}
        c = card.build(sess, r.digest, self.repo, now=160.0)
        self.assertEqual(c["waiting_s"], 60)
        self.assertEqual(c["title"], "Feature X", "sem ai-title, usa o worklog")
        self.assertEqual(c["where"], {"source": "last_answer", "text": "Feito X."})
        self.assertEqual(c["worklog"]["clickup"]["id"], "abcdefg12")
        self.assertEqual(c["worklog"]["current"]["text"], "b")
        self.assertEqual(c["git"]["branch"], "feature/x")
        self.assertEqual(c["git"]["changed_files"], 1)
        s = card.summary(c)
        self.assertEqual(s["branch"], "feature/x")
        self.assertEqual(s["where"], "Feito X.")
        json.dumps(c)  # contrato: serializável

    def test_worktree_from_edited_files_when_worklog_has_none(self):
        self.assertEqual(gitinfo.pick_worktree(None, [str(self.wt / "a.py")], str(self.repo)), str(self.wt))
        self.assertEqual(gitinfo.pick_worktree(None, [], str(self.repo)), str(self.repo))

    def test_slot_worktree_created_by_podium(self):
        git(self.repo, "worktree", "add", "-q", "-b", "feature/tela", str(self.repo.parent / "repo-tela"))
        c = card.build({"session_id": "s", "slot": "tela", "state": "working", "cwd": str(self.repo)}, None, self.repo)
        self.assertEqual(c["git"]["branch"], "feature/tela")
        c = card.build({"session_id": "s", "slot": "outra", "state": "working", "cwd": str(self.repo)}, None, self.repo)
        self.assertEqual(c["git"]["branch"], "master", "sem worktree do slot, cai no cwd")

    def test_mid_turn_does_not_show_previous_answer_as_current(self):
        p = Path(self.tmp.name) / "turno.jsonl"
        rows = [{"type": "user", "timestamp": "2026-11-27T10:00:01Z", "message": {"content": "a"}},
                {"type": "assistant", "timestamp": "2026-11-27T10:00:02Z", "message": {"content": [{"type": "text", "text": "resposta a"}]}},
                {"type": "user", "timestamp": "2026-11-27T10:00:03Z", "message": {"content": "b"}}]
        p.write_text("".join(json.dumps(r) + "\n" for r in rows))
        r = TranscriptReader(p); r.refresh()
        c = card.build({"session_id": "s", "state": "working", "last_assistant_message": "resposta a"}, r.digest, None)
        self.assertIsNone(c["where"], "a mensagem do Stop é do turno anterior")
        self.assertIsNone(c["last_answer"])
        self.assertEqual(c["prev_turn"]["answer"]["text"], "resposta a")
        self.assertEqual(c["last_prompt"]["text"], "b")

    def test_background_turns_generic_wait_into_watching(self):
        from transcript import Digest
        d = Digest(); d.last_answer = {"text": "Revisei o diff; agora é fazer o merge do PR quando os checks passarem.", "ts": 1}
        d.last_prompt = {"text": "x", "ts": 0}
        sess = {"session_id": "s", "state": "waiting_reply"}
        self.assertEqual(card.build(sess, d, None, now=10)["wait_kind"]["key"], "merge")
        d.background = {"b1": {"name": "Bash", "summary": "aws codepipeline", "since": 1}}
        self.assertEqual(card.build(sess, d, None, now=10)["wait_kind"]["label"], "Acompanhando")
        d.last_answer = {"text": "Falta o seu OK para abrir o PR.", "ts": 1}
        self.assertEqual(card.build(sess, d, None, now=10)["wait_kind"]["key"], "pr", "pedido explícito vence")

    def test_prompt_in_transcript_after_send_confirms_delivery(self):
        # a linha com "!" não dispara UserPromptSubmit; o pedido gravado no transcript confirma a entrega
        from transcript import Digest
        d = Digest(); d.last_prompt = {"text": "! gh pr merge 1", "ts": 1000.5}
        self.assertIsNone(card.build({"session_id": "s", "state": "working", "pending_reply_ts": 1000.0}, d, None)["pending_reply_ts"])
        d.last_prompt = {"text": "pedido velho", "ts": 900.0}
        self.assertEqual(card.build({"session_id": "s", "state": "working", "pending_reply_ts": 1000.0}, d, None)["pending_reply_ts"], 1000.0,
                         "pedido de antes do envio não confirma nada")

    def test_finished_background_without_notification_stops_counting(self):
        # medido em 2026-11-28: tarefas com timeout 2400/1500 "rodando" 10 h depois escondiam a sessão da Mestra
        from transcript import Digest
        d = Digest(); d.last_answer = {"text": "Os dois PRs estão abertos; o merge segue com a esteira.", "ts": 10}
        d.last_prompt = {"text": "fez?", "ts": 5}
        d.background = {"a": {"name": "Bash", "summary": "timeout 2400 bash -c 'while …'", "since": 0},
                        "b": {"name": "Bash", "summary": "npm run watch", "since": 0}}
        sess = {"session_id": "s", "state": "waiting_reply"}
        c = card.build(sess, d, None, now=1000)
        self.assertEqual(len(c["background"]), 2, "dentro do prazo, as duas contam")
        self.assertEqual(c["wait_kind"]["label"], "Acompanhando")
        c = card.build(sess, d, None, now=2400 + 121)
        self.assertEqual([b["summary"] for b in c["background"]], ["npm run watch"], "o timeout venceu")
        c = card.build(sess, d, None, now=6 * 3600 + 1)
        self.assertEqual(c["background"], [], "nenhuma passa de 6 h")
        self.assertNotEqual(c["wait_kind"]["label"], "Acompanhando", "volta para a fila e acorda a Mestra")

    def test_card_without_transcript_uses_stop_message(self):
        c = card.build({"session_id": "s", "state": "waiting_reply", "last_assistant_message": "oi"}, None, None)
        self.assertEqual(c["where"], {"source": "stop_hook", "text": "oi"})
        self.assertIsNone(c["git"])


if __name__ == "__main__":
    unittest.main()
