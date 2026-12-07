---
branch: feat/adopter-guard-owner-session-892
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: e58fd8fa4ca374168a548702158a8b4941c5af5bd68eb3c19289d4167cbfed54
reviewed_code_sha256: a2ab8f2afc747da20e2c82bd67bdd8524c8f47432381223e36dc9a9dce2a8826
reviewed_head: 5da77dda404b93a4c34830099219923d9a54535c
findings_total: 9
findings_real: 9
findings_blocking: 3
findings_fixed: 3
tokens: 290000
duration_min: 25
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (agente general-purpose novo, opus, sem o contexto da conversa, só leitura fora do próprio mktemp), 4 passadas sobre o diff contra origin/main, cada achado reproduzido num sandbox com o hook chamado como o runner (JSON no stdin, CLAUDE_PROJECT_DIR, LC_ALL=C)"
nota: "4 passadas: 1ª REJECTED (a casa derivada pelo git-common-dir da raiz, que a sessão reescreve no próprio .git), 2ª REJECTED (a cura fechava um passo; com git worktree repair na raiz, dois passos reabriam), 3ª APPROVED com teto (local_path por symlink), 4ª APPROVED no head 5da77dda4. Defeito anterior achado na 1ª passada (o git da raiz é julgado pelo cwd) foi ao card SAC-915."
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

## Tetos declarados

- Conformidade, não fronteira: a dona é a raiz do projeto (o nome da sessão não chega ao hook, medido no 2.1.337).
- Adotante fora do registro (ou membro com `local_path` por symlink) que redireciona o `.git` e roda `git worktree
  repair` herda a posse, até o SAC-915.
- O ff do checkout principal fica com o maestro: os serviços rodam dali (medido por `docker inspect` em 07/12).
