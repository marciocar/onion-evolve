"""Acordar a Mestra (F10.3): quem entra na espera, quando entregar o aviso e quando ela não está cuidando."""
import unittest

from _support import PODIUM_DIR  # noqa: F401
import wake


def card(sid, state, slot=None, since=0, **kw):
    return {"session_id": sid, "state": state, "slot": slot or sid, "state_since": since, **kw}


class WakeTest(unittest.TestCase):
    def setUp(self):
        self.w = wake.Waker()
        self.cards = {"m": card("m", "waiting_reply", slot="mestra"), "a": card("a", "working")}
        self.w.observe(self.cards, 0)  # 1ª volta: o que já esperava não vira aviso

    def stop(self, sid, state="waiting_reply", t=100, **kw):
        self.cards[sid] = card(sid, state, since=t, **kw)
        self.w.observe(self.cards, t)

    def test_already_waiting_at_startup_is_not_news(self):
        w = wake.Waker()
        w.observe({"a": card("a", "waiting_reply"), "m": card("m", "waiting_reply", slot="mestra")}, 0)
        self.assertEqual(w.inbox, {})

    def test_batches_then_delivers_when_she_is_idle(self):
        self.stop("a", t=100)
        self.assertIsNone(self.w.due(self.cards, False, None, 110), "espera juntar outros avisos")
        self.stop("b", state="waiting_question", t=112, wait_kind=None)
        self.assertEqual(self.w.due(self.cards, False, None, 121), ["a", "b"])
        msg = self.w.message(["a", "b"], self.cards)
        self.assertIn("Pararam esperando o maestro: a (resposta), b (pergunta)", msg)
        self.w.delivered(121)
        self.assertIsNone(self.w.due(self.cards, False, None, 200))

    def test_not_delivered_while_she_works_is_paused_or_maestro_talks_to_her(self):
        self.stop("a", t=100)
        self.cards["m"] = card("m", "working", slot="mestra")
        self.assertIsNone(self.w.due(self.cards, False, None, 200))
        self.cards["m"] = card("m", "waiting_reply", slot="mestra")
        self.assertIsNone(self.w.due(self.cards, True, None, 200), "pausada")
        self.assertIsNone(self.w.due(self.cards, False, 180, 200), "o maestro falou com ela há 20 s")
        self.cards["m"] = card("m", "waiting_reply", slot="mestra", pending_reply_ts=190)
        self.assertIsNone(self.w.due(self.cards, False, None, 200), "mensagem do maestro ainda não confirmada")
        self.cards["m"] = card("m", "waiting_reply", slot="mestra")
        self.assertEqual(self.w.due(self.cards, False, None, 200), ["a"])

    def test_resolved_before_delivery_leaves_the_inbox(self):
        self.stop("a", t=100)
        self.cards["a"] = card("a", "working", since=105)
        self.w.observe(self.cards, 105)
        self.assertEqual(self.w.inbox, {})

    def test_parked_watching_and_mestra_herself_are_not_news(self):
        self.stop("p", t=100, parked=True)
        self.stop("bg", t=100, background=[{"name": "Bash"}])
        self.assertEqual(self.w.inbox, {})

    def test_note_from_helper_reaches_her_without_waiting_the_batch(self):
        self.w.note("Uma ajudante terminou o pedido \"finalize\" na sessão x e deixou no cartão: pronto para a esteira: #9.")
        sids = self.w.due(self.cards, False, None, 1)
        self.assertEqual(sids, [], "só o recado, sem sessão nova")
        self.assertIn("pronto para a esteira: #9", self.w.message(sids, self.cards))
        self.w.delivered(1)
        self.assertIsNone(self.w.due(self.cards, False, None, 2))

    def test_helper_sessions_and_asked_sessions_do_not_wake_her(self):
        self.stop("aj", t=100, slot="mestra-aj-3")
        self.cards["b"] = card("b", "waiting_reply", since=101)
        self.w.observe(self.cards, 101, skip={"b"})
        self.assertEqual(self.w.inbox, {}, "ajudante não é sessão; e a sessão com ajudante cuidando não acorda a principal")

    def test_active_falls_back_to_maestro(self):
        self.assertTrue(self.w.active(self.cards, False, 100))
        self.assertFalse(self.w.active(self.cards, True, 100), "pausada")
        self.stop("a", t=100)
        self.assertFalse(self.w.active(self.cards, False, 100 + wake.STUCK_S + 1), "aviso parado sem ela pegar")
        self.w.delivered(100)
        self.cards["m"] = card("m", "working", slot="mestra", since=100)
        self.assertFalse(self.w.active(self.cards, False, 100 + wake.WORKING_TOO_LONG_S + 1), "presa num turno longo")
        del self.cards["m"]
        self.assertFalse(self.w.active(self.cards, False, 100), "fechada")


if __name__ == "__main__":
    unittest.main()
