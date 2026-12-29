---
branch: docs/parts-with-contract
pr: pendente
date: 2026-12-29
reviewed_diff_sha256: fd6f2a8d427fa3fb21bbb799c3a8c7898b5224a25457de054b1e6a3971eab9d3
reviewed_code_sha256: 69c75981eafe5aa4d58f65ac1c27570caf016f713e9bc9bc18625ac2c65d13d7
reviewed_head: b2e671001a4093079fc3cdd1a33b58ae79d0a24c
findings_total: 31
findings_real: 31
findings_blocking: 7
tokens: 0
duration_min: 0
findings_fixed: 28
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente separado de quem escreveu, em seis leituras, com mandato de refutar"
nota: "tokens e duration_min: 0 = não medidos. A sexta leitura cobriu só a troca de dois links por referência em texto, depois que o gate os apontou como mortos no adotante. Ela achou dois pontos que não bloqueiam: o carimbo deste resíduo, curado aqui, e dois SYNTHESIS.md antigos que ainda dizem aberta uma decisão já selada no grafo, que ficam para o PR dos selos."
---

# Passada adversarial: `docs/parts-with-contract`

## O que muda

Nasce o método «Peças com contrato», com o grafo da decisão, a linha no índice das bases e a ligação no contexto de design. Só documento.

## Achados

Bloquearam sete, todos curados: o teste não conferia ações nem eventos e o texto dava a entender que sim; o exemplo quebrava as próprias regras; dois fatos de fora estavam errados ou vencidos; faltava a ressalva mais forte da fonte; a versão do A2UI era lida como versão da peça; e havia três critérios de uso diferentes. Os outros eram de precisão e linguagem; dois não foram curados por inteiro (abaixo).

## Mutantes

Não se aplica: não há código.

## Limites declarados

- A quarta conferência do método ainda não foi construída em lugar nenhum; o texto diz isso.
- O nome do método é proposta e espera a confirmação do maestro.
- «Arquiteto» e «core», citados no texto, seguem sem explicação para quem é de fora.
- O cabeçalho do índice do contexto de design segue com a data de junho, que já estava vencida.
- O leitor não mediu o lint completo.
