---
branch: docs/delphi-busca-longa-seal
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 21bd07df151afb6d7a22d3d24a97027ea39ae03db5b23d99b37c3264801b0571
reviewed_code_sha256: 3c679f4e59be48926522ba60d6aaae4dcf8bb2ddb65b18f13505a5c0c0789a03
reviewed_head: 523d94c45
findings_total: 1
findings_real: 1
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: APPROVED
elenxo: false
reviewer: "core: autorrevisão do selo; o selador confere o radar --integrity --schema, o contrato e o vocabulário"
nota: "Selo de decisão do maestro em grafo, sem código. Não houve refutador isolado: a refutação foi o próprio Delphi, com 5 sessões em 3 rodadas. tokens e duration_min ficam em 0, não medidos."
---

# Passada adversarial: `docs/delphi-busca-longa-seal`

## O que muda

Um nó novo, D_BUSCA_LONGA_DELPHI_1219, no grafo second-brain-company-brain-2026-11. Ele traz a decisão do maestro, que aprovou o plano do Delphi delphi-busca-longa-1219, e liga ao D_SECOND_BRAIN_CENTRAL_FRAME_1208. O teto do grafo sobe de 234 para 235 nós, com o motivo escrito no `meta:`.

## Achados

1. **(non-blocking)** Defeito de condução: o anon da rodada 2 foi gerado, mas não foi enviado às sessões antes da rodada 3, e o core conduziu e também participou. O defeito está declarado na pergunta do selo. As sessões só viram a crítica cruzada pelas próprias respostas, que citavam as letras da rodada 1.

## Mutantes

Não se aplica: o diff é só grafo. O selador recusa escrita com radar ou contrato reprovados, e saiu com radar exit 0, contrato rc 0 e vocabulário sem achado novo.

## Limites declarados

- O consenso pesa menos pelo defeito de condução acima. É a mesma falha do Delphi second-brain-1210, e por isso ela ganha card: o `decide-delphi.sh propose` deve recusar quando o anon da rodada 2 não foi enviado.
