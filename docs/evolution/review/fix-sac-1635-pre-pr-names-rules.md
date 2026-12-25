---
branch: fix/sac-1635-pre-pr-names-rules
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 1e1347dd23a303d817227826fbf4aa18eb14b9bb5fab6c0efeb838713987baaa
reviewed_code_sha256: d935255623b7b299c4cb804c9135c025e898364a2fb6f8337c74933745f4a150
reviewed_head: 70cb7e64273585b16c09c5d711e43bbae74094dd
findings_total: 6
findings_real: 6
findings_blocking: 1
tokens: 361300
duration_min: 7
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, duas leituras: a primeira reprovou, a segunda aprovou a cura"
nota: "o leitor corrigiu a própria primeira leitura: parte dos casos do core rodou com um carimbo de adotado que sobrou na cópia; refeitos, as conclusões não mudaram"
---

# Passada adversarial: `fix/sac-1635-pre-pr-names-rules`

## O que muda

Antes do gate longo, a etapa `pre-pr` do ciclo confere em menos de um segundo se a revisão isolada da branch ainda vale para o
código de agora, pela mesma conta de código do pr-finalize, e recusa com a causa quando não vale.

## Achados

1ª leitura, REPROVADO, um bloqueante: em repo adotado ou hub, onde a REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)
não vale, a conferência recusava todo resíduo; medido no histórico de um adotante, oito de oito. Curado: a isenção `repo-derivado`
da guarda passa, com caso sobre a guarda real e mutante. Um não bloqueante foi curado no texto.

2ª leitura, APROVADO: os oito seguem para o gate, e no core o código mudado depois da revisão segue recusado.

## Mutantes

Os catorze novos da família `engineer_cycle` morrem pelo caso que os nomeia.

## Limites declarados

- A porta com `role: source` segue a régua do core.
- O `reviewed_head` ou a base que não se mede nesta cópia recusa, como no pr-finalize; «NÃO MEDI» é só a conferência que sai com
  rc fora de 0, 1 e 4.
- O esquema do resíduo e a `origin/main` em dia seguem com o pr-finalize.
- A isenção `ovo-galinha` quase nunca é alcançada com o resíduo já commitado no PR.
- O caminho leve e a entrega por push não conferem o selo.
