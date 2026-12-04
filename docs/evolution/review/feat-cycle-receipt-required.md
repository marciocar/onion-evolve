---
branch: feat/cycle-receipt-required
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: 19fe9e2e3e9429ca33cdd48af49a65432e1d86a204711f033bc634060ecefac1
reviewed_code_sha256: 86c7523f29a056fe50c2ffe789be9ad2a87b9086995992dc0c56baabf0247015
reviewed_head: a4d267eabf49da9c571627c2a1169e4d371a173c
findings_total: 29
findings_real: 27
findings_blocking: 3
tokens: 490000
duration_min: 112
findings_fixed: 12
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: subagentes refutadores isolados (só leitura, mktemp -d), 10 passadas
nota: "Dez passadas de refutadores isolados, cada um sem a conclusão do condutor: a 1ª (10 achados, 2 bloqueantes) e a 2ª (5, 1 bloqueante) REPROVARAM; a 3ª (4, nenhum bloqueante) APROVOU; a 4ª, curta, leu só o commit da cura do achado 1 da 3ª (3d8c66a3b) e APROVOU (3 achados, 2 reais, nenhum bloqueante); a 5ª leu as curas do /engineer:pre-pr (cc333845b, 83971e18e) e APROVOU (5 achados, 4 reais, nenhum bloqueante); a 6ª leu só o carimbo do ciclo e o resíduo (56add2aea), sem código, e APROVOU: o juiz da REGRA 125 dá OK neste PR, medido por delta; a 7ª leu a cura do conflito com a REGRA 121 (9c4f3ed1d: own_commit aceita o commit alcançável de HEAD) e APROVOU (0 bloqueantes); a 8ª leu o carimbo do pre-pr refeito (2922d8c61), sem código, e APROVOU: o juiz da REGRA 125 dá OK e a REGRA 121 não acusa o carimbo; a 9ª leu a cura de duas âncoras de bancada que o CI do #1837 reprovou (e1f471601) e APROVOU; a 10ª conferiu o rebase sobre origin/main (os 30 commits iguais pelo range-diff) e leu o carimbo novo (a4d267eab), sem código. As curas do pre-pr vieram dos 4 revisores da casa em paralelo (meta-specs, código, documentação, testes): 2 bloqueios do revisor de testes curados (y10, x7). tokens e duration_min somam os relatórios, aproximados."
---

# Passada adversarial: `feat/cycle-receipt-required`

## O que muda

SAC-709, fatia 2 do SAC-707: o `/engineer:cycle` deixa de ser contornável por prosa.

- `engineer-cycle.sh advance|check` exige, no ciclo aberto daqui em diante (`receipt_policy: required`), o recibo
  do comando da etapa posterior ao `done_at` da etapa anterior; a recusa distingue «sem recibo» de «artefato
  reprovado» e diz onde o veredito tem de estar (SAC-699).
- Etapa `work` entre validate-task e task-check: subtarefa de cada fase do Phase-Subtask Mapping em Done e um
  recibo de `/engineer:work` por fase; o task-check mede de novo.
- O commit de carimbo depois do pre-pr não força rewind (SAC-732); a cabeça rebaseada com o mesmo código também
  vale; ciclo antigo segue «sem exigência de recibo (legado)».
- REGRA 125: o lint cobra, no PR de maquinaria, o carimbo versionado `docs/evolution/cycle/<CARD>.json` escrito
  pelo pre-pr, com o código do HEAD igual ao do pre-pr (delta só de carimbo quando o pre-pr é ancestral; a
  identidade do código na cabeça rebaseada). Janela SOFT para PR começado antes de 05/12, até 19/12.
- `item.unarchive` do Linear entra no vocabulário da interface e nos cinco adapters (SAC-778).

## Achados

1ª passada (REPROVOU):
1. (blocking, curado 9b66b1688) a etapa work não gravava recibo, e todo carimbo de ciclo novo real reprovava na
   REGRA 125; a bancada fabricava o estado. Agora grava `receipt` e `phase_receipts`; caso (y0) ponta a ponta.
2. (blocking, curado b06069f8d) a janela SOFT se comprava pela data de autor e não expirava. Agora data de commit
   e prazo `LEGACY_SOFT_UNTIL`.
3. (limite) rebaixar o carimbo à mão para `legacy` tira a exigência de recibo: nomeado no Teto.
4. (limite) carimbo de qualquer card aprova: nomeado no Teto.
5. (curado d43dcfcc5) `lint-pr` em HEAD destacado ou git falhando saía rc 0; agora rc 3.
6. (por desenho) rc ≠ 0,1 do juiz vira SOFT «não julgou»: declarado.
7. (limite) `marketplace.json` e `lint-rules.md` toleram como carimbo: nomeado no Teto.
8. (curado bd7e5465c) pr/done recusavam a cabeça rebaseada pelo fechamento.
9. (curado d43dcfcc5) `phase_map` pegava o último id da linha.
10. (limite) repo derivado: a REGRA 125 sai cedo com IS_DERIVED=1.

2ª passada (REPROVOU):
11. (blocking, curado 05cf440dd) linha movida depois do pre-pr não mudava a identidade do código e passava;
    agora, com o pre-pr ancestral, decide o delta; caso (y9).
12. (curado c851a964b, texto) a data de commit também se forja: declarado, o teto é o prazo.
13. (limite) PR legado rebaseado depois de 05/12 vira HARD.
14. (curado c851a964b) ramos de recusa do juiz sem caso: (z1)–(z5) e (x6).
15. (curado c851a964b) corte por tempo de 1 s: `now()` em milissegundos; caso (w7).

3ª passada (APROVOU):
16. (curado 3d8c66a3b) no modo delta o code_id do carimbo era campo morto: trocar só o `pre_pr_head` passava.
    Agora o juiz confere o code_id do `pre_pr_head`; caso (y1t).
17. (limite, SAC-780) com o rebase de rotina, linha movida na mesma função ou em arquivo sem contexto de função
    (JSON, YAML) não muda a identidade do código.
18. (curado 3d8c66a3b, texto) «mesmo hunk» e «três atalhos» não batiam com o código.
19. (curado 3d8c66a3b, texto) a causa do «fora do clone» era o force-push, não clone raso (o CI usa fetch-depth 0).

4ª passada (APROVOU, sobre 3d8c66a3b):
20. (limite) reescrever juntos o `pre_pr_head` e o code_id para um commit posterior passa: é o quinto atalho do
    carimbo editável; este commit não o piora (antes passava sem recalcular nada).
21. (nit) a doutrina diz que o code_id «só decide» fora do modo delta, e a frase seguinte diz que ele também
    confere no delta: redação a acertar junto com o SAC-780.
22. (não medido, raro) o pre-pr calcula o code_id com o `origin/main` local; se ele estiver atrás do ponto de
    fork, o carimbo legítimo diverge do que o CI calcula.

5ª passada (APROVOU, sobre cc333845b e 83971e18e):
23. (limite) se gravar a etapa pre-pr falha depois do carimbo, o card já recebeu o comentário de aceite; o advance seguinte comenta de novo (comentário duplicado).
24. (limite) o pre-pr do caminho trivial recusa sem code_id, embora o juiz nunca o leia em carimbo trivial; a lib viaja com o condutor (vendor-manifest leva .claude/validation), então não quebra caminho que viaja hoje. Fica para o SAC-782.
25. (non-blocking) o y11 não mede que a função da REGRA 125 é chamada, e só o ramo SOFT tem mutante: SAC-782.
26. (nit) o caminho leve recusa o pr sem recibo do /engineer:pr; só o pre-pr tem caso (x7): SAC-782.

7ª passada (APROVOU, sobre 9c4f3ed1d):
28. (limite) PR que importa histórico de outro repo (merge, subtree) deixa os commits dele no HEAD, e citar um deles passa; já valia no CI (fetch-depth 0 traz as branches em refs/remotes). Hoje o HEAD tem 1 raiz e 0 subtree. Superação barata: acusar quando o HEAD tiver mais de uma raiz. SAC-782.
29. (limite) carimbo seguido de rebase ou amend: o pre_pr_head sai do HEAD e a REGRA 121 reprova, local e no CI; o erro aparece, não passa calado.

## Mutantes

Bancada `engineer_cycle` + `cycle_receipt`: 199 passaram, 0 falharam. Cada exigência tem caso e mutante
provado load-bearing pelos refutadores: v1–v4, w0–w7, x1–x6, y0, y1, y1r, y1s, y1t, y4b, y5a, y5b, y7–y9, z1–z5.

## Limites declarados

- O carimbo é arquivo do PR: editável por quem o commita; quatro atalhos nomeados no Teto da doutrina (3, 4, 7, 17) e o quinto aqui (20).
- Com o rebase de rotina, a garantia contra linha movida é só da identidade do código: SAC-780.
- Recibo prova invocação, não execução; o leitor de recibos não confere sessão nem transcript; mensagem de par
  como prompt digitado segue a medir (SAC-729).
- Este próprio PR é legado (1º commit de 04/12): se for rebaseado depois de 05/12, a REGRA 125 o reprova HARD.
- SAC-779: o card nascer com o nó no grafo e o merge fechar card e nó ficou para outra fatia.
