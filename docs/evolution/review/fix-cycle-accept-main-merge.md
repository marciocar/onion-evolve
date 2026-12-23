---
branch: fix/cycle-accept-main-merge
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 7da96f38cf7ac217ff8346804bd5d8bbc681f84f2a6df16946c543a23b3efbdd
reviewed_code_sha256: 1e4fd4ea2fb8341c8d3e4d39955ccd05a7e026771110ae1f432b81f6d541001e
reviewed_head: 5556d2d3a5f0d320d01b7878681c384a3759bb99
findings_total: 20
findings_real: 20
findings_blocking: 5
tokens: 768989
duration_min: 27
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "refutador isolado (opus), só leitura, em clone temporário, três leituras: o diff e dois deltas; outro refutador leu os dois selos, em duas leituras"
nota: "tokens só do primeiro refutador, somados do transcrito, sem cache lido; duração aproximada pelo horário das três leituras"
---

# Passada adversarial: `fix/cycle-accept-main-merge`

## O que muda

- O condutor do ciclo e a REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos) aceitam a junção limpa com
  a branch de integração feita depois do pre-pr. A junção é refeita com `git merge-tree` e a árvore tem de ser a mesma.

## Achados

Bloqueantes, todos curados:

1. `git merge -s ours` passava: a árvore ficava igual à do pre-pr e a junção nunca era refeita. Anterior ao PR.
2. Gitlink trocado passava com `ignore = all` no `.gitmodules`. Anterior ao PR.
3. Driver de merge do git config com nome reservado (`text`, `unspecified`) passava edição escondida.
4. Documento mais gitlink trocado saía como trivial no caminho leve e no `lint-pr`. Anterior ao PR.

Não bloqueantes curados: `merge=union`, a base do PR não era lida, e a REGRA 125 recusava a junção limpa.

Dois selos do maestro no grafo, lidos à parte (c9a901914..021d6a98f e 5556d2d3a): 1 bloqueio e 5 não bloqueantes.

5. O nó do Nango soava como serviço já no ar e omitia a licença a confirmar para clientes. Curado em 5556d2d3a.

Também curados: o que vem do plano da vps-ops está atribuído a ele, o sentido notebook → VPS, as três perguntas no
`locator` e o limite do que não vai.

## Mutantes

Um por condição, todos pegos. `engineer_cycle`, `cycle_receipt`, `cycle_classify` e `shell_pipefail_robustness`:
413 verificações certas, 0 falhas. O caso real da onion-factory (PR 72 dela) é aceito num clone.

## Limites declarados

- O `x_guard` do `Q_VPS_PULSE` cita o épico KG-162, porque o selador recusa id `KG-vps-N`; a narrativa diz o card.
- A narrativa do `Q_VPS_PULSE` diz que a tela lê o retrato em local, sem dizer que o envio ainda será construído.

- O `done` aceita se alguém empurrar direto na integração um merge com os pais trocados.
- `origin/main` local velha pode aceitar um commit que o remoto já reescreveu, porque a etapa não busca.
- A integração sai da worktree, e sem ref dela o condutor cai para `origin/main`.
- Junção em que os dois lados mexeram num arquivo com atributo `merge` recusa; no core, é o caso da bancada.
- Conflito só em projeção gerada recusa.
- O `lint-pr` local, sem `GITHUB_BASE_REF`, não prevê o CI para PR de hotfix.
- Config global do git quebrada recusa com mensagem que não diz a causa.
