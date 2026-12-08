---
branch: feat/adopter-guard-owner-session-892
pr: 1867
date: 2026-12-08
reviewed_diff_sha256: 602eb61bec2a2349642eedc30e3f109425a6a39291e360baa0e6402ec1d63f27
reviewed_code_sha256: eb1f9e440c0040084acb439ae0b8bfc8f8fb85d41ec5c354e4dc6698eeb8f3e2
reviewed_head: 72a7a0072c5cbdf0977dfb1ef2bbb4d1ba837dda
findings_total: 16
findings_real: 16
findings_blocking: 5
findings_fixed: 5
tokens: 690000
duration_min: 55
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (agente general-purpose novo, opus, sem o contexto da conversa, só leitura fora do próprio mktemp), 7 passadas sobre o diff contra origin/main, cada achado reproduzido num sandbox com o hook chamado como o runner (JSON no stdin, CLAUDE_PROJECT_DIR, LC_ALL=C)"
nota: "7 passadas: 1ª REJECTED (a casa derivada pelo git-common-dir da raiz, que a sessão reescreve no próprio .git), 2ª REJECTED (a cura fechava um passo; com git worktree repair na raiz, dois passos reabriam), 3ª APPROVED com teto (local_path por symlink), 4ª APPROVED no head 5da77dda4, 5ª REJECTED sobre a cura do pre-pr (399a97286 com a cópia de trabalho: checkout <branch> -- e push origin HEAD; ref ambígua origin/main), 6ª REJECTED sobre 415b39cc3 (curas da 5ª confirmadas; global do git com valor separado por espaço escondia o subcomando, anterior ao diff), 7ª APPROVED sobre 4bd958f4f e o delta até 72a7a0072 (só a limpeza da bancada). Defeito anterior achado na 1ª passada (o git da raiz é julgado pelo cwd) foi ao card SAC-915."
---

# Passada adversarial: `feat/adopter-guard-owner-session-892`

## O que muda

A guarda do adotante (`pretooluse-adopter-guard.sh`, `lib/adopter-scope.sh`) passa a honrar a `owner_session` do
`members.yaml` de origin/main do core: a sessão dona registrada escreve nas worktrees dos repos dela sem a concessão
de 30 dias por linha. A derivada sai na forma da linha do `owner-grants.tsv` e cai no mesmo juiz (lista fechada de
git, push amarrado à branch, forma estrita). O checkout principal e o fast-forward dele seguem vetados.

## As passadas

| # | Veredito | Achado | Cura |
|---|---|---|---|
| 1 | REJECTED | a casa vinha do git-common-dir da raiz; a sessão aponta o próprio `.git` para a dona e herda a posse (rc 2 → 0) | a raiz fora do `local_path` só vale registrada na `worktree list` da casa; casos o8/o8b e mutante |
| 1 | (anterior) | com o `.git` redirecionado, o git «da raiz» escreve no repo alheio já em origin/main | card SAC-915 |
| 1 | teto | a `owner_session` virou concessão de escrita; posse marcada como proposta em comentário vale | declarado na KB §6.2 |
| 1 | menores | parser aceitava `- id:` em qualquer indentação; alvo sem `integration_branch`; `stash` divide `refs/stash`; mutantes do o6 | parser só com 2 espaços; tetos declarados; mutante do o6 cobre as duas condições |
| 2 | REJECTED | `git worktree repair` na raiz (passa, SAC-915) põe a raiz na lista da dona: dois passos reabrem | o fallback não roda quando a raiz é `local_path` de outro membro («SELF»); caso o8c e mutante; teto do adotante fora do registro declarado |
| 3 | APPROVED | `local_path` por symlink se comporta como fora do registro (nenhum no registro real) | declarado na KB |
| 4 | APPROVED | head 5da77dda4: lib e hook iguais à 3ª passada; edições só de texto e da montagem da bancada | — |
| 5 | REJECTED | sobre a cura do pre-pr (gitdirs lidos sem processo; casos o4e/o9/o10/o6b): `checkout <branch> --` troca de branch e `push origin HEAD` empurra a trocada, até a integration_branch (juiz anterior, a derivação o herda) | o juiz só aceita `checkout -- <caminhos>`; caso o4f, o1e e mutante |
| 5 | menor | `origin/main` resolve antes uma tag ou branch local de mesmo nome no core: posse forjada | leitura por `refs/remotes/origin/main`; caso o12 e mutante |
| 5 | anterior | `.git` numa subpasta (da raiz ou da worktree concedida) desvia o git | comentário no SAC-915 |
| 5 | teto | ref simbólica e `commondir` no `.git` do alvo; worktree com caminho relativo (git 2.48+) | declarados na KB §6.2 |
| 6 | — | as duas curas da 5ª fazem o que prometem (checkout, stash, rebase, push e a ref do registro testados) | — |
| 6 | REJECTED (anterior) | `--namespace x`, `--config-env a=b`, `--git-dir X`, `--work-tree X` com espaço: o valor passava por subcomando e o juiz calava, para a dona (troca de branch) e para a não dona (commit alheio, ref do registro no core) | a forma com espaço vira `--opt=valor` antes de achar o subcomando (a lista de invocation-lines.sh); casos o2c, o4h, o12b e mutantes |
| 6 | teto | `reset --hard`/`merge`/`restore -s` de outra branch mudam o conteúdo da concedida, não a branch | declarado na KB §6.2 |
| 7 | APPROVED | 4bd958f4f: nenhuma outra global consome a palavra seguinte no git 2.43; a forma estrita segue passando; a forma com espaço é julgada igual à com `=`; o delta até 72a7a0072 é só a limpeza da bancada | — |

## Tetos declarados

- Conformidade, não fronteira: a dona é a raiz do projeto (o nome da sessão não chega ao hook, medido no 2.1.337).
- Adotante fora do registro (ou membro com `local_path` por symlink) que redireciona o `.git` e roda `git worktree
  repair` herda a posse, até o SAC-915.
- O ff do checkout principal fica com o maestro: os serviços rodam dali (medido por `docker inspect` em 07/12).

## Estado no PR

A bancada local rodou verde no head 72a7a0072: `adopter_owner_session` 52/52 e `adopter_guard` 176/176. O pre-pr
(fan-out de 4 revisores de branch) não teve bloqueante; o custo no caminho quente foi ao SAC-935.
