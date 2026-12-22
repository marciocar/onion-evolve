---
branch: docs/cross-repo-nodes-fresh-1222
pr: 1965
date: 2026-12-22
reviewed_diff_sha256: dc00f7fceaff269426a814d84ad30f922e3f9fdc0fb3ec03a1b16772447a46a1
reviewed_code_sha256: 055986e04316beab4a9c1f1409d705f4bd95fb63f2337021af282bf7170f621d
reviewed_head: df631d618
findings_total: 6
findings_real: 5
findings_blocking: 0
tokens: 209389
duration_min: 5
findings_fixed: 2
verdict: APPROVED
elenxo: true
reviewer: "opus: 1ª passada isolada só de leitura (67d43e44e), APPROVED; 2ª passada isolada, só leitura em cópia mktemp, só do delta desde a 1ª (datas, comentário e private-cite), APPROVED"
nota: "tokens e duração somam as duas passadas, medidos pelo harness (103186 tokens e 134 s; 106203 tokens e 186 s). O carimbo é o sha «atual» do review-artifact-check sobre o índice do commit da cura, por decisão do team-lead; a 2ª passada leu 2d0878e18 com o patch do delta aplicado, que é o conteúdo do df631d618"
---

# Passada adversarial: `docs/cross-repo-nodes-fresh-1222`

## O que muda

Atualiza o frescor de dois nós abertos e parqueados do core, Q_MA_CROSS_REPO e
Q_COORD_KGSSOT_ARESTA_ENTRE_REPOS_URL_FIXADA. O verified_at passa a 2026-12-22 (a leitura do core; a evidência é de 2026-12-13), o x_review_after a 2027-01-12, e o
verified_against aponta para E_CROSS_REPO_TRIGGER_CHECK_1213 no kg-ssot, citado por `private-cite:<id>` (o repo é privado). A data do próximo
review_after no x_wait e na narrativa acompanha, e o verified_against anterior fica guardado na narrativa. Status,
rótulos e arestas não mudam.

## Achados

**1ª passada (head 67d43e44e): APPROVED, 3 reais, 0 bloqueantes.**

1. **Não bloqueante (limite):** a main do kg-ssot já reescreveu o nó de evidência depois do commit medido: 22
   candidatos viraram 20, e os sinais de inbox passaram de 11 para 9. A conclusão (o gatilho não disparou) é a mesma,
   e o verified_against do core não cita essas contagens. O pin no commit medido é proposital.
2. **Não bloqueante, curado depois do rebase:** o verified_at tinha ficado em 2026-12-13, a data da evidência,
   e não a da leitura do core. A gramática do grafo separa o fato da verificação: verified_at é quando quem
   verifica mediu. Passou a 2026-12-22 nos dois nós, e o 2026-12-13 ficou no verified_against como data da medida
   do kg-ssot. O comentário do parque no grafo de coordenação acompanha (2026-12-22). O radar e o contrato deram rc 0.
3. **Não bloqueante, curado:** o comentário da l.60 de `coordenacao-sessoes-2026-10.kg.yaml` ainda datava
   o carimbo do parque em 2026-11-21. Hoje diz 2026-12-22, a mesma data da cura do achado 2. O radar e o contrato deram rc 0 depois da cura.

**2ª passada, só do delta (datas, comentário e private-cite): APPROVED, 2 reais e 1 não real, 0 bloqueantes.**
A cópia foi montada sobre o merge-base do PR. O private-repo-cite-check deu rc 0, também com `--private-repos`
apontando o repo citado. Os 4 marcadores são distintos, um por citação, com id de 22 caracteres e só id de nó depois
do `#`. Radar e contrato deram rc 0 nos dois grafos, e o delta tem 7 linhas trocadas em 2 arquivos.

O delta traz também uma cura pedida pelo team-lead, que não é achado de passada: a REGRA 121 (um grafo tocado não cita repo que terceiro não consegue conferir) acusava os
dois nós, porque citavam o repo privado por dono/repo e por repo@commit. A citação virou `private-cite:<id>` no
verified_against e no verified_against anterior guardado na narrativa.
4. **Não real:** o nome nu do repo e o caminho da pesquisa seguem na prosa herdada da main. A gramática
   (kg-grammar.md) deixa o nome ficar e proíbe URL, repo@sha e dono/repo.
5. **Não bloqueante (limite):** a tabela privada que resolve os 4 marcadores (id → repo, commit e caminho) mora no
   repo privado do dono, onde este PR não escreve. As resoluções foram entregues ao team-lead para o dono registrar.
6. **Não bloqueante (limite, decisão no merge):** um commit anterior deste PR, já empurrado, traz o dono/repo e o
   commit do repo privado. O delta cura a árvore, não o histórico da branch: um merge commit leva esse commit à main,
   e o squash não. Reescrever a branch pede force-push, que é decisão do maestro.

## Os confirmed de maior impacto dos grafos editados

E_MA_MARKET_CURADORIA_PROPOSTA_1028, C_MA_PADRAO_DE_MERCADO_PRIMEIRO_1028 e C_MA_MATRIZ_DO_MAESTRO_1028 tratam do
desenho do Company Brain (repo por audiência, padrão de mercado primeiro, quem escreve em cada contexto). Nenhum deles
fala do frescor da aresta entre repos, e este diff não propõe nada que os contrarie: só re-carimba nós parqueados.

## Mutantes

Não se aplica: o diff é dado de grafo, sem código de guarda.

## Limites declarados

- Achados 1, 5 e 6 acima.
- O pre-commit rodou pelo checkpoint declarado (ONION_PRECOMMIT_CHECKPOINT=1). A bancada local estava vermelha em
  plugin_bundle (a, b2) e selector_per_file (a) já na origin/main @ 7743ab124, fora deste diff. O gate final é o CI.
