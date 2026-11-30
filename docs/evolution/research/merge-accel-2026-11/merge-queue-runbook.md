# Fila de merge do GitHub no core: passo a passo (SAC-625, cura 2)

> **Estado em 2026-11-30: NÃO aplicável.** Nó: `E_MERGE_QUEUE_SO_EM_ORGANIZACAO` (grafo `merge-accel-2026-11`). O maestro selou o trem de merge local primeiro (opção 1); a fila nativa só reabre se a medida do trem falhar. As peças (o spec e o `merge_group`) ficam paradas na branch LOCAL docs/merge-accel-queue, sem PR. A fila de merge só existe em repositório de **organização**
> (fonte primária: `github/docs`, `data/reusables/gated-features/merge-queue.md`: «available in any public
> repository owned by an organization, or in private repositories owned by organizations using GitHub
> Enterprise Cloud»). O core `marciocar/onion-evolve` é de dono **User**. Este roteiro fica pronto para o
> dia em que o maestro decidir levar o repo a uma organização. Nada aqui foi aplicado.

## O que a branch local docs/merge-accel-queue traz (insumo parado da opção 2)

| Peça | O que faz |
|---|---|
| `ops/github-ruleset-main.merge-queue.json` | o ruleset de hoje **mais** a regra `merge_queue` (lote de até 5 PRs, 2 lotes testando ao mesmo tempo, `ALLGREEN`, rebase, 45 min de teto por check) |
| `merge_group` em `onion-selftest.yml` e `onion-validate.yml` | os dois checks exigidos (`selftest-gate`, `lint-onion-artifacts`) passam a rodar no ramo temporário da fila. Sem isso a fila trava: o check exigido nunca chega. Num repo sem fila, o gatilho fica inerte. |

Por que esses parâmetros:

- **`max_entries_to_build: 2`**: cada lote roda a bancada completa em 7 faixas. Dois lotes ao mesmo tempo
  dão 14 jobs, abaixo do teto de 20 jobs simultâneos do plano Free, e sobra vaga para os PRs.
- **`max_entries_to_merge: 5`**: a leva de 30/11 tinha 7 PRs, então entram em 2 lotes em vez de 7 CIs.
- **`ALLGREEN`**: cada PR do lote precisa passar. Com `HEADGREEN`, um PR vermelho no meio entraria se o
  último do lote passasse.
- **`REBASE`**: o mesmo método do caminho verificado de hoje.

## Os atos do maestro, em ordem

1. **Decidir e criar a organização** (Free basta para repo público) e transferir o repo:
   *Settings → General → Danger Zone → Transfer ownership*. O GitHub redireciona a URL antiga. Antes,
   meça o que cita `marciocar/onion-evolve`: `members.yaml`, os remotes das worktrees e dos adotantes,
   `ops/publish-door.sh`, as portas e o `marketplace.json`.
2. **Ensaiar o ruleset novo** sem aplicar:
   `ONION_RULESET_SPEC=ops/github-ruleset-main.merge-queue.json bash ops/apply-ruleset-main.sh --dry-run`
3. **Aplicar**, como ato do maestro:
   `! ONION_RULESET_SPEC=ops/github-ruleset-main.merge-queue.json bash ops/apply-ruleset-main.sh`
4. **Trocar o spec padrão**, num PR revisado: o conteúdo de `ops/github-ruleset-main.merge-queue.json` passa
   a ser o `ops/github-ruleset-main.json`.

## O que muda no caminho verificado (fica para depois da organização)

- Com a regra `merge_queue` no ruleset, o caminho rápido do `ops/pr-merge-verified.sh` **para de valer
  sozinho**: ele recusa o bypass quando o ruleset tem regra além dos checks («o bypass a contornaria
  junto»). Isso é o comportamento certo, porque o lote da fila é que passa a testar a árvore combinada.
- O «strict local» (a base na ponta, com auto-rebase) passa a ser trabalho da fila. O caminho da fila no
  verificado (enfileirar com `gh pr merge N --rebase`, esperar o estado MERGED e ler o motivo quando a fila
  tira o PR) só pode ser provado num repo de organização. Por isso ele fica fora deste PR, como passo
  seguinte nomeado.

## Como a fila monta e testa os lotes (fonte primária)

- O PR entra num `merge_group` junto com a versão mais nova da main e os PRs à frente dele. Esse grupo vive
  num ramo temporário `gh-readonly-queue/main/…`.
- O workflow tem de responder a `merge_group`. Sem isso, «status checks will not be triggered … The merge
  will fail as the required status check will not be reported».
- Se o lote falha (check exigido vermelho, conflito ou teto de tempo), o PR sai da fila, e a fila refaz o
  ramo temporário sem ele.
