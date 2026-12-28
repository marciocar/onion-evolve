---
branch: fix/push-judge-git-env
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: 307321043b6fba0c86d73949c90b57877c7e978052e51fc9fbfe002a9438580d
reviewed_code_sha256: ccf398ba82269b47b4f1861d13048b7e9d1d6d054f01f4ba53ac585c999920ef
reviewed_head: 342ebb6ffe641e476f83ed9f908a2c6ca07a2157
findings_total: 11
findings_real: 11
findings_blocking: 1
tokens: 0
duration_min: 60
findings_fixed: 8
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em três rodadas"
nota: "tokens: 0 = não medido. A última rodada APROVOU a árvore f25fd6f21, com o código idêntico a este head: depois dela só houve rebase e a junção dos commits."
---

# Passada adversarial: `fix/push-judge-git-env`

## O que muda

O juiz do push decide pelo destino efetivo, e a batuta dourada vale só no core.

## Achados

1. A primeira rodada reprovou, e a cura entrou antes da segunda. Curado.
2. A mensagem da recusa dava uma causa que podia não ser a da linha. Curado.
3. A recusa do pull ensinava o comando errado. Curado.
4. A leitura de um texto muito longo era lenta. Curado.
5. Os demais curados, e os três que ficam como limite, estão no registro privado do card.

## Mutantes

Um por ramo novo, todos mortos nas 12 famílias tocadas: rc 0, nenhuma falha. Contra o corpus de comandos reais: nenhuma recusa nova.

## Limites declarados

- A leitura é camada de conformidade, não fronteira de segurança.
- Os três limites restantes ficam no registro privado do card, por serem de trava.
