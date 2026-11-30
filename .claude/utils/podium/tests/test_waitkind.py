import unittest

from _support import PODIUM_DIR  # noqa: F401
import waitkind

# Finais reescritos a partir das 9 sessões reais de um repositório adotante (2026-11-28).
CASES = {
    "O build está em andamento desde 12:14; agora são 12:40. Voltei a acompanhar e aviso quando terminar.": "deploy",
    "Testes verdes no master e na develop. Falta só o seu OK para abrir o PR para o master, com a gêmea na develop.": "pr",
    "Pre-pr limpo.\n\n**Posso abrir o PR?** Lembrando que merge no master é deploy de produção.": "pr",
    "Próximo passo: você roda o roteiro qa-fase-2.md e me conta o que deu diferente do esperado.": "test",
    "Um achado bloqueia o merge: filtrar as parcelas canceladas. Falta você decidir se eu cobro ela no DM.": "decision",
    "O código está pronto. Falta você confirmar se aplico os ajustes A, B, C e D antes do pre-pr.": "decision",
    "Veredito: READY FOR PR. Posso abrir o PR para o master e o gêmeo para a develop?": "pr",
    "Não tem nada pendente: os comandos já terminaram. O que você quer que eu faça agora?": "none",
    "Revisei o diff; agora é fazer o merge do PR #2143 quando os checks passarem.": "merge",
    "Qual dos dois nomes você prefere para a coluna?": "decision",
    "Ficou assim mesmo, ou mudo a cor?": "question",
    "Pronto, apliquei a mudança.": "reply",
    "": "reply",
}


class WaitKindTest(unittest.TestCase):
    def test_cases(self):
        for text, key in CASES.items():
            self.assertEqual(waitkind.classify(text)["key"], key, text)


if __name__ == "__main__":
    unittest.main()
