---
branch: docs/linear-active-window
pr: pendente
date: 2026-12-03
reviewed_diff_sha256: edf1b3dd25ef67e679efdf29406bb92e72554afd61e8c002e64429172533bfe3
reviewed_code_sha256: 49840dd078fd5bc7c547e12d096f303358623faf277b2f3490250f1c0bcc1f61
reviewed_head: 7bb35249c
findings_total: 7
findings_real: 7
findings_blocking: 4
tokens: 48602
duration_min: 2
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (sonnet, só leitura) + projection-safety.sh + private-name-check.sh"
nota: "a 2ª verificação foi mecânica (as duas guardas de vazamento verdes em 2b16d4db7), não um 2º refutador"
---

# Passada adversarial: `docs/linear-active-window`

## O que muda

Um grafo novo, `docs/onion/graph/linear-parked-2026-12.kg.yaml`: um nó por card do Linear fora da janela ativa (193), mais a decisão D_LINEAR_JANELA_ATIVA_1203. O Linear recusou criar item no teto de 250 (265 abertos em 03/12); o maestro escolheu a janela ativa e exigiu que todos estivessem mapeados antes de arquivar.

## Achados

1. (blocking) Q_LINEAR_SAC_558: label com o slug do repo privado de um adotante e o nome comercial — label neutro.
2. (blocking) Q_LINEAR_SAC_561: nome comercial de cliente — label neutro.
3. (blocking, achado pelo projection-safety, não pelo refutador) Q_LINEAR_SAC_487: termo sensível da fonte privada — label neutro.
4. (non-blocking) Q_LINEAR_SAC_702 e Q_LINEAR_SAC_687: ids de membro que a REGRA 36 trata como termo de cliente — label neutro.
5. (non-blocking) Q_LINEAR_SAC_580: label difere do título (`~/` trocado) — mantido: o kg-contract-check reprova `~/` como caminho de máquina (REGRA 99).
6. (non-blocking) números «59 citados, 5 entregues» e «já citado em outro grafo» sem reverificação pelo refutador — medidos pela sessão (workflow de triagem e git grep), declarados.

Completude conferida pelo refutador: 193 ids da lista = 193 nós, trace certo em todos.

## Mutantes

Não se aplica: só dado de grafo, nenhuma guarda nova.

## Limites declarados

- O nó tem só o título do card: o valor (agrupamento, duplicados, dependências, dor) é passe posterior.
- Os 72 cards da janela ativa ainda não têm, todos, um nó próprio: cobertura completa card↔nó é trabalho seguinte.

7. (blocking, catraca de nomes da kg-ssot no pr-finalize) sete códigos ambíguos ou sem termo nos títulos (I3, r1, D0, E3, r9) viraram glosa nos labels.
- Superação A aplicada (enriquecimento determinístico); a narrativa a partir da descrição fica para a B (passe de valor com glosa), porque a descrição crua traz códigos que a catraca de nomes reprova.
- 2ª passada do refutador isolado sobre 7bb35249c: APROVADO (vazamento nenhum; x_cited_by 61/61 conferidos em origin/main; DEPENDS_ON 8 + x_parent_card 5 = 13 pais do backup; 193/193).
