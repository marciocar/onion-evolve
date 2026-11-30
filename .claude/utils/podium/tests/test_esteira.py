"""Esteira de merge (F11.1) com um `gh` falso: propor, aprovar, mergear preso ao commit, gêmea, marcador e parada."""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from _support import PODIUM_DIR  # noqa: F401
import esteira as es

SHA_A, SHA_B, SHA_C = "a" * 40, "b" * 40, "c" * 40


class FakeGh:
    def __init__(self):
        self.prs = {
            2137: {"number": 2137, "title": "Remoção", "state": "OPEN", "baseRefName": "master", "headRefOid": SHA_A,
                   "mergeable": "MERGEABLE", "statusCheckRollup": [], "url": "u"},
            2147: {"number": 2147, "title": "Remoção (gêmea)", "state": "OPEN", "baseRefName": "develop", "headRefOid": SHA_A,
                   "mergeable": "MERGEABLE", "statusCheckRollup": [{"name": "secret-scan", "conclusion": "SUCCESS"}], "url": "u"},
            2148: {"number": 2148, "title": "Contestações", "state": "OPEN", "baseRefName": "master", "headRefOid": SHA_B,
                   "mergeable": "MERGEABLE", "statusCheckRollup": [], "url": "u"},
        }
        self.merged = []

    def __call__(self, argv):
        if argv[:3] == ["gh", "pr", "list"]:
            base = argv[argv.index("--base") + 1]
            return subprocess.CompletedProcess(argv, 0, json.dumps([p for p in self.prs.values()
                                                                   if p["baseRefName"] == base and p["state"] == "OPEN"]), "")
        if argv[:3] == ["gh", "pr", "view"]:
            p = self.prs.get(int(argv[3]))
            return subprocess.CompletedProcess(argv, 0 if p else 1, json.dumps(p) if p else "", "" if p else "not found")
        if argv[:3] == ["gh", "pr", "merge"]:
            n, sha = int(argv[3]), argv[argv.index("--match-head-commit") + 1]
            if self.prs[n]["headRefOid"] != sha:
                return subprocess.CompletedProcess(argv, 1, "", "head commit changed")
            self.prs[n]["state"] = "MERGED"
            self.merged.append((n, argv[4], sha))
            return subprocess.CompletedProcess(argv, 0, "", "")
        raise AssertionError(argv)


class EsteiraTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.gh = FakeGh()
        self.e = es.Esteira(Path(self.tmp.name), es.Gh(Path("/tmp"), exec_fn=self.gh))
        self.sent, self.ended = [], []
        self.cards = {"s1": {"state": "working"}, "s2": {"state": "working"}}

    def tick(self, now):
        return self.e.tick(self.cards, lambda sid, t: self.sent.append((sid, t)), self.ended.append, now)

    def propose_two(self):
        return self.e.propose([{"pr": 2137, "sid": "s1"}, {"pr": 2147, "sid": "s1"}, {"pr": 2148, "sid": "s2"}], "mestra", 1)

    def test_twin_pairs_by_commit_and_needs_owner(self):
        b = self.propose_two()
        self.assertEqual([i["pr"] for i in b["items"]], [2137, 2148])
        self.assertEqual(b["items"][0]["twin"]["pr"], 2147)
        self.assertEqual(b["status"], "proposed")
        with self.assertRaises(es.EsteiraError):
            self.e.propose([{"pr": 2148, "sid": "s2"}], "mestra")  # já há um esperando aprovação

    def test_twin_found_on_github_when_not_listed(self):
        b = self.e.propose([{"pr": 2137, "sid": "s1"}], "mestra", 1)
        self.assertEqual(b["items"][0]["twin"]["pr"], 2147, "a gêmea aberta na develop com o mesmo commit")

    def test_delegation_auto_approves_only_covered_tasks(self):
        self.e.delegate(["s1"], until=1000, now=1)
        b = self.e.propose([{"pr": 2148, "sid": "s2"}], "mestra", 2)
        self.assertEqual(b["status"], "proposed", "s2 não foi delegada")
        self.e.cancel()
        b = self.e.propose([{"pr": 2137, "sid": "s1"}], "mestra", 3)
        self.assertEqual((b["status"], b["approved_by"]), ("running", "delegação do maestro"))

    def test_delegation_expires_and_does_not_cover_terminal_proposals(self):
        self.e.delegate(["s1"], until=10, now=1)
        self.assertEqual(self.e.propose([{"pr": 2137, "sid": "s1"}], "terminal", 2)["status"], "proposed",
                         "a delegação é para a Mestra")
        self.e.cancel()
        self.assertEqual(self.e.propose([{"pr": 2137, "sid": "s1"}], "mestra", 20)["status"], "proposed", "venceu")

    def test_risky_halt_holds_the_line_but_keeps_the_delegation(self):
        self.e.delegate([], None, now=1, everything=True)
        self.e.propose([{"pr": 2137, "sid": "s1"}], "mestra", 2)
        self.gh.prs[2137]["headRefOid"] = SHA_C  # commit mudou: risco, nada foi mergeado
        self.tick(10)
        self.assertTrue(self.e.view_delegation()["active"], "a parada não cancela mais a delegação")
        with self.assertRaises(es.EsteiraError) as cm:
            self.e.propose([{"pr": 2148, "sid": "s2"}], "mestra", 20)
        self.assertIn("Só o maestro", str(cm.exception), "parada com risco segura a esteira")
        self.e.cancel()  # o maestro libera
        self.assertEqual(self.e.propose([{"pr": 2148, "sid": "s2"}], "mestra", 30)["status"], "running")

    def test_harmless_halt_clears_itself_when_everything_merged(self):
        self.e.delegate([], None, now=1, everything=True)
        self.e.propose([{"pr": 2147, "sid": "s1"}], "mestra", 2)
        self.e.batch.update(status="halted", halt={"reason": "a sessão do #2147 encerrou antes"})
        self.gh.prs[2147]["state"] = "MERGED"
        b = self.e.propose([{"pr": 2148, "sid": "s2"}], "mestra", 20)
        self.assertEqual(b["status"], "running", "o lote parado já tinha entrado: fecha e segue")

    def test_forever_everything_delegation_covers_new_sessions_and_pending_batch(self):
        b = self.e.propose([{"pr": 2148, "sid": "nova"}], "mestra", 1)
        self.assertEqual(b["status"], "proposed")
        self.e.delegate([], None, now=2, everything=True)
        self.assertEqual(self.e.view()["status"], "running", "o lote que esperava é aprovado ao delegar")
        self.assertTrue(self.e.delegated(["qualquer-uma"], now=10 ** 12), "sem prazo, todas as sessões")

    def test_refuses_closed_failing_conflicting_or_orphan(self):
        for mut, msg in ((lambda p: p.update(state="MERGED"), "aberto"),
                         (lambda p: p.update(statusCheckRollup=[{"name": "ci", "conclusion": "FAILURE"}]), "falhando"),
                         (lambda p: p.update(mergeable="CONFLICTING"), "conflito")):
            gh = FakeGh(); mut(gh.prs[2148])
            (Path(self.tmp.name) / msg).mkdir()
            e = es.Esteira(Path(self.tmp.name) / msg, es.Gh(Path("/tmp"), exec_fn=gh))
            with self.assertRaises(es.EsteiraError) as cm:
                e.propose([{"pr": 2148, "sid": "s2"}], "mestra")
            self.assertIn(msg, str(cm.exception))
        with self.assertRaises(es.EsteiraError):
            self.e.propose([{"pr": 2148, "sid": None}], "mestra")

    def test_nothing_runs_before_approval(self):
        self.propose_two()
        self.assertIsNone(self.tick(10))
        self.assertEqual(self.gh.merged, [])

    def test_full_run_merges_pinned_twin_then_waits_for_marker(self):
        self.propose_two(); self.e.approve(5)
        self.gh.prs[2137]["mergeable"] = "UNKNOWN"
        self.assertIsNone(self.tick(10), "GitHub ainda calculando: pergunta de novo")
        self.assertEqual(self.gh.merged, [])
        self.gh.prs[2137]["mergeable"] = "MERGEABLE"
        ev = self.tick(20)
        self.assertEqual(self.gh.merged, [(2137, "--merge", SHA_A), (2147, "--merge", SHA_A)], "master e a gêmea, presos ao commit")
        self.assertIn("gêmea #2147", ev)
        self.assertEqual(self.sent[0][0], "s1")
        self.assertIn("ESTEIRA OK #2137", self.sent[0][1])
        self.assertIn("/meta:diary", self.sent[0][1])
        # resposta antiga (antes do envio) e parada sem marcador não andam a esteira
        self.cards["s1"] = {"state": "waiting_reply", "last_answer": {"text": "ESTEIRA OK #2137", "ts": 15}}
        self.assertIsNone(self.tick(30))
        self.cards["s1"] = {"state": "waiting_reply", "last_answer": {"text": "A pipeline está no Build.", "ts": 40}}
        self.assertIsNone(self.tick(41))
        self.cards["s1"] = {"state": "waiting_reply", "last_answer": {"text": "Tudo certo.\nESTEIRA OK #2137", "ts": 50}}
        self.assertIn("em produção", self.tick(51))
        self.assertEqual(self.ended, ["s1"], "a sessão finalizada é encerrada")
        self.tick(60)  # próximo: #2148
        self.assertEqual(self.gh.merged[-1], (2148, "--merge", SHA_B))
        self.cards["s2"] = {"state": "waiting_reply", "last_answer": {"text": "ESTEIRA OK #2148", "ts": 70}}
        self.assertIn("lote concluído", self.tick(71), "fecha na mesma volta do último PR")
        self.assertEqual(self.e.view()["status"], "done")
        self.assertIsNone(self.tick(80))

    def test_develop_only_item_needs_no_session(self):
        # a gêmea sozinha na develop: sem pipeline de produção, não espera relatório (medido em 2026-11-28)
        self.e.propose([{"pr": 2147, "sid": "s1"}], "mestra", 1); self.e.approve(2)
        self.cards["s1"] = {"state": "ended"}
        ev = self.tick(10)
        self.assertIn("mergeado na develop", ev)
        self.assertEqual(self.e.view()["status"], "done")
        self.assertEqual(self.sent, [], "nenhuma instrução a uma sessão")
        self.assertEqual(self.gh.merged, [(2147, "--merge", SHA_A)])

    def test_commit_changed_after_approval_halts_without_merging(self):
        self.propose_two(); self.e.approve(5)
        self.gh.prs[2137]["headRefOid"] = SHA_C
        ev = self.tick(10)
        self.assertIn("mudou depois da aprovação", ev)
        self.assertEqual(self.e.view()["status"], "halted")
        self.assertEqual(self.gh.merged, [])
        self.assertIsNone(self.tick(20), "parada fica parada")

    def test_pipeline_failure_halts_everything(self):
        self.propose_two(); self.e.approve(5)
        self.tick(10)
        self.cards["s1"] = {"state": "waiting_reply", "last_answer": {"text": "ESTEIRA FALHOU #2137: Deploy, timeout no ECS", "ts": 30}}
        ev = self.tick(31)
        self.assertIn("Deploy, timeout no ECS", ev)
        self.assertEqual(self.e.view()["status"], "halted")
        self.tick(40)
        self.assertEqual([m[0] for m in self.gh.merged], [2137, 2147], "o #2148 não entra depois da falha")
        self.assertEqual(self.ended, [])

    def test_session_gone_halts(self):
        self.propose_two(); self.e.approve(5)
        self.tick(10)
        self.cards["s1"] = {"state": "ended"}
        self.assertIn("encerrou antes", self.tick(20))

    def test_state_survives_restart(self):
        self.propose_two(); self.e.approve(5); self.tick(10)
        again = es.Esteira(Path(self.tmp.name), es.Gh(Path("/tmp"), exec_fn=self.gh))
        self.assertEqual(again.view()["items"][0]["state"], "waiting_report")

    def test_marker_counts_only_on_its_own_line(self):
        self.assertIsNone(es.marker(2137, "Quando terminar respondo ESTEIRA OK #2137 conforme pedido."))
        self.assertIsNone(es.marker(2137, "Não vou escrever ESTEIRA FALHOU #2137 ainda."))
        self.assertEqual(es.marker(2137, "Pipeline verde.\n\n`ESTEIRA OK #2137`")[0], "OK")
        self.assertEqual(es.marker(2137, "**ESTEIRA FALHOU #2137**: deploy caiu"), ("FALHOU", "deploy caiu"))

    def test_cancel_during_a_slow_tick_never_merges_after_it(self):
        import threading
        self.propose_two(); self.e.approve(2)
        slow, real = threading.Event(), self.gh.__call__
        def gh(argv):
            if argv[:3] == ["gh", "pr", "view"]:
                slow.set(); threading.Event().wait(0.3)
            return real(argv)
        self.e.gh = es.Gh(Path("/tmp"), exec_fn=gh)
        t = threading.Thread(target=self.tick, args=(3,)); t.start()
        slow.wait(2)
        merged_before_cancel = list(self.gh.merged)
        self.e.cancel()  # espera a volta em curso terminar; nada roda depois dele
        t.join()
        after = list(self.gh.merged)
        self.tick(4)
        self.assertEqual(self.gh.merged, after, "nenhum merge depois do cancelar")
        self.assertEqual(self.e.view()["status"], "cancelled")
        self.assertGreaterEqual(len(after), len(merged_before_cancel))


if __name__ == "__main__":
    unittest.main()
