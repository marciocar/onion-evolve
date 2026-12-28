---
branch: fix/sac-1519-cycle-done-integration-delta
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 78477920ffee8f28013e25ed5fa3ca0fa15406f2acdea4a1e9c82dbf5e5014c7
reviewed_code_sha256: 9ec18568bf6e1b961b2332e9b845ebac2ef93a273757d63462fb795074ff0e65
reviewed_head: bbc7f2d4a085fbc89ad6dc9caa3bf2bc5f1f51e0
findings_total: 9
findings_real: 9
findings_blocking: 1
tokens: 0
duration_min: 27
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente separado de quem escreveu, com o motor de verdade em repos próprios, em duas rodadas"
nota: "tokens: 0 = não medido. Depois da leitura entrou só o título da lista de limites da doutrina, pedido pelo próprio leitor."
---

# Passada adversarial: `fix/sac-1519-cycle-done-integration-delta`

## O que muda

As etapas `pr` e `done` do ciclo deixam de recusar um PR legítimo quando a branch juntou a main, por merge ou rebase, depois do `pre-pr`. Código próprio mudado depois do `pre-pr` segue recusado.

## Achados

1. **(blocking)** A doutrina dizia que arquivo com `merge=` só recusa com git antigo. Falso: quando foi o `union` que juntou, recusa sempre. Texto e mensagem corrigidos.
2. O `textconv` do git config podia esconder código a mais na cabeça rebaseada. Curado, com caso e mutante.
3. O título da lista de limites não cobria os que aceitam a mais. Corrigido.
4. A cabeça rebaseada não confere a base do PR. Já existia; card SAC-1712 e limite declarado.
5. O selo da revisão também não desliga o conversor de texto do git. Fora desta mudança; card próprio.
6. Os outros quatro são de redação ou de bancada antiga, sem efeito no veredito de nenhum caso medido.

As três formas que derrubaram a versão anterior saem certas: rebase-merge, reversão parcial e merge que é a própria cabeça do PR.

## Mutantes

São 12 na mudança, e os 12 morrem. A família inteira deu 546 verdes e nenhuma falha antes da última cura; depois dela, o leitor rodou os casos tocados.

## Limites declarados

- Arquivo que só fecha pelo `union` recusa como conflito: rebase e o `pre-pr` de novo.
- `CYCLE_BASE` acima de um commit da branch esconde esse commit na cabeça rebaseada: use só o sha que a recusa imprime.
- `CYCLE_BASE` que não resolve recusa, mas pode dizer «o código mudou» em vez de «não medi».
- O `done` mede a cabeça do PR, não o commit que o squash ou o rebase gravou na integração.
