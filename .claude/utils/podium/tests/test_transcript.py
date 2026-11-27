import json
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import transcript as tr

T0 = "2026-11-27T10:00:{:02d}.000Z"


def user(text, sec, **extra):
    return {"type": "user", "timestamp": T0.format(sec), "message": {"role": "user", "content": text}, **extra}


def tool_result(sec):
    return {"type": "user", "timestamp": T0.format(sec),
            "message": {"content": [{"type": "tool_result", "tool_use_id": "x", "content": "ok"}]}}


def assistant(sec, text=None, tools=()):
    blocks = [{"type": "text", "text": text}] if text else []
    for name, inp in tools:
        blocks.append({"type": "tool_use", "id": f"t{sec}", "name": name, "input": inp})
    return {"type": "assistant", "timestamp": T0.format(sec), "message": {"content": blocks}}


def recap(text, sec):
    return {"type": "system", "subtype": "away_summary", "timestamp": T0.format(sec),
            "content": text + " (disable recaps in /config)"}


def write(path, rows, partial_tail=b""):
    with open(path, "wb") as f:
        for r in rows:
            f.write(json.dumps(r, separators=(",", ":")).encode() + b"\n")
        f.write(partial_tail)


class DigestTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "s.jsonl"

    def tearDown(self):
        self.tmp.cleanup()

    def read(self):
        r = tr.TranscriptReader(self.path)
        r.refresh()
        return r

    def test_basic_card_fields(self):
        write(self.path, [
            {"type": "permission-mode", "permissionMode": "auto"},
            user("migrar auth para JWT", 1),
            {"type": "ai-title", "aiTitle": "Migração de auth"},
            assistant(2, "Vou começar.", [("Bash", {"command": "pnpm test\n--watch"}),
                                          ("Edit", {"file_path": "/w/a.ts"}),
                                          ("Read", {"file_path": "/repo/.claude/sessions/auth-jwt/plan.md"})]),
            tool_result(3),
            assistant(4, "Pronto: rotas migradas."),
            {"type": "pr-link", "prNumber": 12, "prUrl": "https://github.com/o/r/pull/12"},
            recap("Estamos migrando auth. Falta você aprovar o PR.", 9),
        ])
        d = self.read().digest
        self.assertEqual(d.title, "Migração de auth")
        self.assertEqual(d.first_prompt["text"], "migrar auth para JWT")
        self.assertEqual(d.last_prompt["text"], "migrar auth para JWT")
        self.assertEqual(d.last_answer["text"], "Pronto: rotas migradas.")
        self.assertEqual(d.turn_tools, {"Bash": 1, "Edit": 1, "Read": 1})
        self.assertEqual(d.turn_files, ["/w/a.ts"])
        self.assertEqual(d.turn_commands, ["pnpm test"])
        self.assertEqual(d.prs, [{"number": 12, "url": "https://github.com/o/r/pull/12"}])
        self.assertEqual(d.permission_mode, "auto")
        self.assertEqual(d.recap["text"], "Estamos migrando auth. Falta você aprovar o PR.")
        self.assertTrue(d.recap_is_fresh())
        self.assertEqual(d.latest_worklog(), "auth-jwt")

    def test_recap_before_last_prompt_is_stale(self):
        write(self.path, [user("a", 1), recap("velho", 2), user("b", 3), assistant(4, "resposta b")])
        d = self.read().digest
        self.assertFalse(d.recap_is_fresh())
        self.assertEqual(d.last_prompt["text"], "b")

    def test_previous_turn_moves_up(self):
        write(self.path, [user("a", 1), assistant(2, "resposta a"), user("b", 3)])
        d = self.read().digest
        self.assertEqual((d.prev_prompt["text"], d.prev_answer["text"]), ("a", "resposta a"))
        self.assertEqual(d.last_prompt["text"], "b")
        self.assertIsNone(d.last_answer, "o turno novo começa sem resposta")

    def test_turn_texts_keep_the_whole_turn(self):
        rows = [user("valida", 1), assistant(2, "Disparei as lentes."),
                assistant(3, None, [("Agent", {"description": "lente"})]),
                assistant(4, "# Relatório\n- A) ajuste 1\n- B) ajuste 2"),
                assistant(5, "Espero você confirmar se aplico A e B.")]
        write(self.path, rows)
        d = self.read().digest
        self.assertEqual([t["text"][:10] for t in d.turn_texts], ["Disparei a", "# Relatóri", "Espero voc"])
        self.assertEqual(d.last_answer["text"], "Espero você confirmar se aplico A e B.")
        write(self.path, rows + [user("sim", 6)])
        self.assertEqual(self.read().digest.turn_texts, [], "pedido novo começa um turno vazio")

    def test_new_prompt_resets_turn(self):
        write(self.path, [user("a", 1), assistant(2, "x", [("Edit", {"file_path": "/f"})]), user("b", 3)])
        d = self.read().digest
        self.assertEqual(d.turn_files, [])
        self.assertIsNone(d.last_answer)

    def test_non_human_user_rows_are_filtered(self):
        write(self.path, [
            user("<command-name>/clear</command-name>", 0),
            user("pedido real", 1),
            user("<task-notification>x</task-notification>", 3),
            user("resumo da compactação", 4, isCompactSummary=True),
            user("meta", 5, isMeta=True),
            user("subagente", 6, isSidechain=True),
            user("[Request interrupted by user]", 7),
            user("[Request interrupted by user for tool use]", 8),
            tool_result(7),
            {"type": "system", "subtype": "compact_boundary"},
        ])
        d = self.read().digest
        self.assertEqual(d.last_prompt["text"], "pedido real")
        self.assertEqual(d.compactions, 1)

    def test_slash_command_counts_as_human_prompt(self):
        write(self.path, [user("pedido", 1),
                          user("<command-message>engineer:help</command-message>\n<command-name>/engineer:help</command-name>\n"
                               "<command-args>pr</command-args>", 2),
                          user("<command-name>/cost</command-name>\n<command-message>cost</command-message>\n<command-args></command-args>", 3),
                          user("<local-command-stdout>Total cost: $0.01</local-command-stdout>", 4)])
        d = self.read().digest
        self.assertEqual(d.last_prompt["text"], "/cost")
        write(self.path, [user("<command-message>engineer:help</command-message>\n<command-name>/engineer:help</command-name>\n"
                               "<command-args>pr</command-args>", 2)])
        self.assertEqual(self.read().digest.last_prompt["text"], "/engineer:help pr")

    def test_bash_mode_line_counts_as_human_prompt(self):
        write(self.path, [user("pedido", 1),
                          user("<bash-input> gh pr merge 2137 --merge</bash-input>", 2),
                          user("<bash-stdout>(Bash completed with no output)</bash-stdout><bash-stderr></bash-stderr>", 3)])
        self.assertEqual(self.read().digest.last_prompt["text"], "! gh pr merge 2137 --merge")

    def test_history_last_turns(self):
        rows = []
        for i in range(8):
            rows += [user(f"pedido {i}", 2 * i), assistant(2 * i + 1, f"resposta {i}", [("Bash", {"command": "x"})])]
        rows += [user("<task-notification>x</task-notification>", 30), user("último", 40)]
        write(self.path, rows)
        h = tr.history(self.path, 3)
        self.assertEqual([t["prompt"] for t in h], ["pedido 6", "pedido 7", "último"])
        self.assertEqual(h[1]["answer"], "resposta 7")
        self.assertIsNone(h[2]["answer"], "turno atual ainda sem resposta")
        self.assertEqual(tr.history(Path(self.tmp.name) / "nada.jsonl"), [])

    def test_background_tasks_start_and_finish(self):
        bash = {"type": "assistant", "timestamp": T0.format(2), "message": {"content": [
            {"type": "tool_use", "id": "tu1", "name": "Bash",
             "input": {"command": "for i in $(seq 1 80); do aws codepipeline get-pipeline-execution; done", "run_in_background": True}}]}}
        result = {"type": "user", "timestamp": T0.format(3), "message": {"content": [
            {"type": "tool_result", "tool_use_id": "tu1", "content": "Command running in background with ID: bfzonusw7. Output is being written to: /tmp/x"}]}}
        fg = {"type": "assistant", "timestamp": T0.format(4), "message": {"content": [
            {"type": "tool_use", "id": "tu2", "name": "Bash", "input": {"command": "ls"}}]}}
        write(self.path, [user("acompanha", 1), bash, result, fg])
        r = self.read()
        self.assertEqual(list(r.digest.background), ["bfzonusw7"])
        self.assertEqual(r.digest.background["bfzonusw7"]["summary"], "for i in $(seq 1 80); do aws codepipeline get-pipeline-execution; done")
        with open(self.path, "a") as f:
            f.write(json.dumps(user("<task-notification>\n<task-id>bfzonusw7</task-id>\n<status>stopped</status>\n</task-notification>", 9)) + "\n")
        r.refresh()
        self.assertEqual(r.digest.background, {}, "aviso de término tira a tarefa")

    def test_recap_suffix_variants(self):
        write(self.path, [{"type": "system", "subtype": "away_summary", "timestamp": T0.format(1),
                           "content": "Tudo pronto. (turn off recaps in /config)"}])
        self.assertEqual(self.read().digest.recap["text"], "Tudo pronto.")

    def test_archived_worklogs_ignored_and_latest_wins(self):
        write(self.path, [user("a", 1), assistant(2, None, [
            ("Read", {"file_path": "/r/.claude/sessions/_archived/x/plan.md"}),
            ("Read", {"file_path": "/r/.claude/sessions/old/plan.md"})]),
            assistant(3, None, [("Bash", {"command": "cat /r/.claude/sessions/new/context.md"})])])
        d = self.read().digest
        self.assertNotIn("_archived", d.worklogs)
        self.assertEqual(d.latest_worklog(), "new")

    def test_partial_last_line_and_incremental_append(self):
        write(self.path, [user("a", 1)], partial_tail=b'{"type":"assistant","timest')
        r = self.read()
        self.assertIsNone(r.digest.last_answer)
        with open(self.path, "ab") as f:
            f.write(b'amp":"' + T0.format(2).encode() + b'","message":{"content":[{"type":"text","text":"oi"}]}}\n')
        self.assertTrue(r.refresh())
        self.assertEqual(r.digest.last_answer["text"], "oi")
        self.assertFalse(r.refresh(), "sem bytes novos, nada muda")
        with open(self.path, "ab") as f:
            f.write(json.dumps(user("b", 3), separators=(",", ":")).encode() + b"\n")
        r.refresh()
        self.assertEqual(r.digest.last_prompt["text"], "b")

    def test_truncated_file_reloads(self):
        write(self.path, [user("a", 1), assistant(2, "x")])
        r = self.read()
        write(self.path, [user("z", 5)])
        r.refresh()
        self.assertEqual(r.digest.first_prompt["text"], "z")

    def test_large_file_head_tail_and_far_markers(self):
        filler = {"type": "api-request", "blob": "y" * 60_000}
        rows = [user("primeiro pedido", 1), {"type": "ai-title", "aiTitle": "Título antigo"},
                {"type": "pr-link", "prNumber": 7, "prUrl": "u7"}]
        rows += [filler] * 200  # ~12 MB, maior que a cauda de 8 MB
        rows += [user("último pedido", 50), assistant(51, "resposta final")]
        write(self.path, rows)
        old = tr.TAIL_BYTES
        try:
            r = self.read()
        finally:
            tr.TAIL_BYTES = old
        d = r.digest
        self.assertGreater(self.path.stat().st_size, tr.TAIL_BYTES)
        self.assertEqual(d.first_prompt["text"], "primeiro pedido")
        self.assertEqual(d.last_prompt["text"], "último pedido")
        self.assertEqual(d.title, "Título antigo", "achado pela busca reversa")
        self.assertEqual(d.prs[0]["number"], 7)
        self.assertEqual(r.offset, self.path.stat().st_size, "offset no fim exato")
        with open(self.path, "ab") as f:
            f.write(json.dumps(assistant(52, "depois"), separators=(",", ":")).encode() + b"\n")
        r.refresh()
        self.assertEqual(d.last_answer["text"] if r.digest is d else r.digest.last_answer["text"], "depois")

    def test_last_prompt_beyond_first_tail_window(self):
        filler = {"type": "api-request", "blob": "y" * 60_000}
        rows = [user("pedido longe", 1)] + [filler] * 160 + [assistant(9, "fim")]  # ~9,6 MB depois do pedido
        write(self.path, rows)
        d = self.read().digest
        self.assertEqual(d.last_prompt["text"], "pedido longe", "a cauda foi ampliada")
        self.assertEqual(d.last_answer["text"], "fim")

    def test_unknown_types_and_garbage_are_tolerated(self):
        with open(self.path, "wb") as f:
            f.write(b'not json\n[1,2]\n{"type":"novo-tipo-2027","x":1}\n')
            f.write(json.dumps(user("ok", 1)).encode() + b"\n")
        self.assertEqual(self.read().digest.last_prompt["text"], "ok")

    def test_missing_file(self):
        r = tr.TranscriptReader(Path(self.tmp.name) / "nope.jsonl")
        self.assertFalse(r.refresh())

    def test_recent_prs_dedup_most_recent_first(self):
        pr = lambda n: {"type": "pr-link", "prNumber": n, "prUrl": f"u{n}"}
        write(self.path, [pr(1), pr(2), pr(1), pr(3), pr(4)])
        self.assertEqual([p["number"] for p in self.read().digest.prs], [4, 3, 1])


if __name__ == "__main__":
    unittest.main()
