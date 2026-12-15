---
branch: fix/pre-merge-commit-gate
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: f0ebcd7a249cb8e82325f11b172d8eea6ebab757a53fcbf7bc1dfd161e3048c2
reviewed_code_sha256: efd4ec35c8802e270cb4c5cc4dd4739670b8aa57bbe3883d2b424d75b8ea744e
reviewed_head: 72c3db3c0
findings_total: 68
findings_real: 50
findings_blocking: 6
tokens: 1484499
duration_min: 43
findings_fixed: 42
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (general-purpose, contexto limpo), 12 passadas"
nota: "68 = 50 reais + 18 nits contados das passadas 4 a 10 (as passadas 1 a 3 não separaram nits). tokens e minutos são a soma das 12 passadas medidas pelo harness. Reais declarados como LIMITE: A4 da 7ª, os dois da 10ª, os três non-blocking da 11ª e os dois da 12ª. A 11ª e a 12ª revisaram só o delta do pré-PR e da cura."
---

# Passada adversarial: `fix/pre-merge-commit-gate` (SAC-1023)

## O que muda

Este PR conserta o SAC-1023: um merge sem conflito pulava o gate, porque o git chama o `pre-merge-commit` e não o
`pre-commit`, e o Onion não instalava esse hook.

- **Hook novo.** O `.githooks/pre-merge-commit` (core) e o template do adotante rodam o pre-commit irmão com
  `ONION_PRE_MERGE_COMMIT=1`, e param o merge se o gate mudar o índice. Os dois levam o trampolim de worktree.
- **Instalador.** O `install-onion-githook.sh` passa a provisionar o pre-merge-commit sem nunca sobrescrever hook
  alheio. Ele vai para o sidecar junto do pre-commit quando o pre-commit ativo é de terceiro.
- **Desenho (B), aprovado pelo core: o `--update` deixa o merge PENDENTE.**
  - O `vendor-branch.sh` roda `merge --no-commit --no-ff`. Um merge que falha sem conflito sai com exit 15.
  - O `durable-commit.sh` conclui o merge com os hooks ligados. Ele só aceita o tip da `onion/vendor`, por sha, sem
    conflito pendente e na mesma branch; fora disso, exit 4.
  - A conclusão usa `--cleanup=strip -F MERGE_MSG`, com o `#` fixado quando o `core.commentChar` é `auto`, em qualquer
    caixa. Os arrays vazios estão na forma segura para bash 3.2/4.3.
- **Opção (a), decisão do core: o `lint-staged` fica fora de todo commit de merge.** Um aviso diz o sha. O
  `lint-artifacts` e o `commit-msg` rodam sempre.
- **Merge local na default branch:** fica barrado, de propósito, com uma mensagem que aponta branch + PR.
- **Nada no fluxo do `--update` conclui ou apaga o merge pendente.**
  - A prova de vida do gate recusa, e o instalador a adia.
  - Re-rodar o `--update` para com rc 2 em três lugares: no `adopt.md`, que olha o `$TARGET` e as worktrees
    `chore/onion-update-*`; no `dedicated-branch.sh`; e no `vendor-branch.sh`.
- **Relatório e verificadores.** O `applied-delta.sh` mede o índice quando o merge está pendente. O
  `prove-gate-blocks.sh` e o `verify-adopter-gate.sh` recusam um pre-merge-commit que não seja executável.

## Achados

A causa de cada achado segue o eixo do grafo da curadoria `review-pass-convergence-2026-12` (SAC-1226, por que o
refutador reprova em várias passadas): **cura-nova** (introduzida por uma correção desta branch),
**superfície-não-lida** (já existia e ninguém olhou) e **lacuna-da-bancada** (comportamento sem prova).

| Passada | Escopo | Reais | Bloq. | Curados | Causa (o que se sabe) |
|---|---|---|---|---|---|
| 1 | branch | 9 | 1 | 8 | não classificada achado a achado. O bloqueante derrubou a tese do gate adiado, e o core aprovou o desenho (B). O merge na main ficou declarado como pretendido |
| 2 | delta | 9 | 1 | 8 | o bloqueante foi **cura-nova**: a regra só pelo sha da `onion/vendor` deixava o `lint-staged` em todo `git merge develop`. O core decidiu pela opção (a). O `--no-verify` interno do vendor ficou declarado |
| 3 | delta | 6 | 1 | 6 | não classificada achado a achado: vazamento de env, prova do conflito, strip de linha legítima, contagem MM, docs |
| 4 | delta | 5 | 0 | 5 | **cura-nova**: o awk ignorava o commentChar e a tesoura. Voltou o strip, e veio a prova (m17b) |
| 5 | delta | 2 | 0 | 2 | **cura-nova**: o strip regrediu com `commentChar=auto`. A cura fixou o `#` (m9e) |
| 6 | delta | 3 | 1 | 3 | **cura-nova** com **lacuna-da-bancada**: o array vazio sob `set -u` derruba o bash 3.2/4.3 (a bancada só roda o bash do sistema). O `_nv` vazio já existia antes desta branch, e `AUTO`/`Auto` não eram reconhecidos |
| 7 | **branch inteira, com inventário** | 4 | 1 | 3 | **superfície-não-lida**: A1 (a sonda apaga o merge, bloqueante), A2 (o checkout do re-run) e A4 (HARD herdado, declarado). **cura-nova**: A3 (pre-commit de terceiro) |
| 8 | curas da 7ª, com inventário | 2 | 0 | 2 | **superfície-não-lida**: R1 («Já atualizado» com merge aberto) e R2 (o `stash` do `dedicated-branch`) |
| 9 | delta, com inventário | 2 | 0 | 2 | **superfície-não-lida**: o `MERGE_HEAD` é por worktree. **lacuna-da-bancada**: o mutante do (m23) morria por outro motivo |
| 10 | delta, com inventário | 2 | 0 | 0 | **superfície-não-lida**: o falso positivo do `$TARGET`. **lacuna-da-bancada**: falta mutante para essa linha. Os dois ficaram declarados (abaixo) |

**Leitura para o SAC-1226.**
- **Passadas 2 a 6 (só delta):** cada uma achou sobretudo defeitos da cura anterior (**cura-nova**) e convergiu
  devagar. O mesmo trecho, a conclusão do merge, foi reaberto cinco vezes.
- **Passada 7 (branch inteira, com inventário explícito da superfície no brief):** achou um bloqueante que as seis
  anteriores não viram. A1 vivia num arquivo fora do diff, `ops/verify-adopter-gate.sh`, e mesmo assim no caminho
  crítico.
- **Passadas 8 a 10:** com o inventário no brief, foram de 2 reais cada, sem bloqueante, todos na mesma classe
  (escritores do checkout que vêm antes do merge).
- **Conclusão:** os números confirmam o veredito do grafo. A superfície não lida domina, e só o delta não basta. O
  teto de 4 rodadas foi passado: esta branch é anterior à decisão do SAC-1226 e só a adotou a partir da 7ª passada.

## Mutantes

A família `pre_merge_commit` tem os casos m1 a m25, cada um com um mutante que morde:

| Grupo | Casos |
|---|---|
| Hook | m1, m2, m3, m7, m4, m5 |
| Merge pendente e commit durável | m6, m13, m9 a m9e, m11, m12, m18, m16, m19 |
| Relatório | m17, m17b |
| `lint-staged` | m14, m14b |
| Docs, main e prova | m10, m15, m8 |
| Escritores do `--update` | m20, m21, m21b, m22, m23 (com controle sem mutação), m24, m25 |

As 23 famílias da adoção somam **448 verdes e 0 falhas**, com lint 0 HARD. O bash 3.2/4.3 foi medido em container: a
adoção comum, o `VERIFY=1` e a conclusão do merge saem com rc 0.

## Limites declarados

- **`lint-staged` no merge** (decisão do core, opção a). O que se stageia durante um merge pendente não passa pelo
  `lint-staged`: o conflito resolvido à mão, ou uma mudança do maestro antes de concluir. A rede de proteção é o CI do
  adotante. A recomendação é deixar o `.claude/` no `.prettierignore` e no ignore do eslint.
- **HARD herdado barra merge limpo** (A4 da 7ª passada). O lint julga a árvore inteira, então um adotante que já tem
  um HARD tem também todo `git merge`/`git pull` sem conflito barrado. É o mesmo veto do commit comum, com o mesmo
  caminho: `--no-verify` declarado.
- **Assinatura e commentChar.** Uma linha da assinatura do adotante que comece com o commentChar sai da mensagem de
  merge. A conclusão à mão com `core.commentChar=auto` precisa do `-c core.commentChar='#'`, e o `adopt.md` ensina.
- **Merge local na default branch** é barrado de propósito (decisão do core), e a mensagem aponta branch + PR.
- **Commit interno do vendor-branch.** Ele usa `ONION_DURABLE_VERIFY=0`, uma escolha declarada (2ª passada).
- **Falso positivo conservador** (achado 1 da 10ª passada). Com o farol aceso e outra sessão no meio de um merge
  próprio no checkout do alvo, a parada do `adopt.md` barra o `--update` com rc 2 e um conselho de abortar que não
  cabe. Não perde dado. A cura possível é só incluir o `$TARGET` quando ele estiver numa `chore/onion-update-*`.
- **Linha do `$TARGET` sem mutante** (achado 2 da 10ª passada). Nenhum caso fixa a entrada do `$TARGET` no laço da
  parada. O (m25) só cobre a worktree irmã.
- **Outros estados de operação.** A prova de vida protege só o `MERGE_HEAD`. Um cherry-pick ou revert em andamento
  (`CHERRY_PICK_HEAD`, `REVERT_HEAD`) seguiria exposto à sonda. Isso fica fora do fluxo do `--update` (nit da 8ª).
- **Mutantes que mordem só pelo texto.** O mutante do (m21b) morde só pelo texto, porque na cópia da bancada o
  verificador não é alcançável. O (m21) não confere a mensagem da recusa.
- **Portabilidade fora da bancada.**
  - O bash 3.2/4.3 só tem a guarda estática (m19) na bancada; a prova comportamental foi feita em container, à
    parte.
  - Um git anterior à 2.31 não tem `--path-format`, e nele a conclusão sairia com a mensagem de instalação.
  - O trecho do `adopt.md` exige bash (process substitution).
- **Bancada.** A família `pre_merge_commit` monta dezenas de repos de brinquedo. A exposição a flake sob carga já foi
  vista no notebook: um worker do `durable_commit` morreu.

## Pré-PR (2026-12-15): os quatro revisores do branch

Os quatro revisores do `/engineer:pre-pr` (metaspec, código, documentação e cobertura) leram o HEAD `51d4347f3`.
Não houve bloqueante. O que entrou no mesmo fluxo:

- **Código.**
  - O `write-tree` do `pre-merge-commit` falha fechado: um índice travado pela IDE pulava a checagem calado (B1).
  - A prova de vida reprova o pre-commit do Onion sem o `pre-merge-commit` ao lado (M2, caso m28).
  - A recusa por merge pendente do `vendor-branch.sh` subiu para antes da precheck da remota e do bootstrap da vendor
    (B2).
  - O commit durável AVISA quando o pre-commit ativo não é o do Onion (M1, ver o limite abaixo).
- **Cobertura.**
  - O merge com conflito concluído por `git commit` na default branch (m15b).
  - O `pre-merge-commit` não executável na prova de vida (m8b).
- **Doc.**
  - O ADR dos githooks diz que a guarda de default branch é só do core, e registra os limites deste resíduo.
  - O ADR do vendor-branch descreve o merge pendente e o exit 4 e o exit 15.
  - O `contributing.md` e o `ci.md` ganharam o `pre-merge-commit`.

Limites novos, declarados:

- **Pre-commit de terceiro no commit durável** (M1). Com husky encadeado ou sidecar, o commit que conclui o merge roda
  o pre-commit ATIVO. Um formatador nele (`lint-staged` com `prettier --write`) reescreveria o framework que chega.
  Pular os hooks reabriria o merge sem gate do adotante cujo husky encadeia o Onion, então os hooks seguem ligados e o
  risco é dito por AVISO. A defesa é o `.claude/` no `.prettierignore`, que o `adopt.md` já recomenda.
- **`write-tree` que falha DEPOIS do gate** sai com «o gate corrigiu o índice». Falha fechado, com a mensagem imprecisa.
- **Sem caso:**
  - o trampolim do `pre-merge-commit` numa worktree (o código é o mesmo do trampolim do pre-commit, que tem família);
  - o `AUTO` em caixa alta do commentChar;
  - o `MERGE_MSG` vazio;
  - o HEAD destacado no merge pendente;
  - os ramos de no-op e de template ausente do instalador.

## 11ª passada (só o delta do pré-PR, 56fb04548)

Um bloqueante, nascido da própria cura M2 do pré-PR:
- **O defeito.** A prova de vida reconhecia o pre-commit «do Onion» pelo texto «Onion pre-commit». O instalador reconhece pela marca do cabeçalho (`ONION_MARK`).
- **O cenário.** O hook mesclado à mão a partir do sidecar, sem o cabeçalho, fica com o irmão em `pre-merge-commit.onion`. A prova de vida o reprovava (rc 0 na base, rc 1 depois), e rodar o instalador de novo não curava.
- **A cura (opção a, escolhida pelo core).** A checagem lê o `ONION_MARK` do próprio instalador, uma fonte só. A marca ilegível é dita como NÃO verificado.
- **Os casos.** O m28 ganhou a marca e uma cópia com o instalador ao lado, com controle intacto. O m28b, novo, prova que o hook mesclado sem a marca passa; o mutante dele volta à marca divergente.

**Lição:** quando duas peças precisam reconhecer a mesma coisa, a marca vem de uma fonte só. Uma checagem nova com reconhecimento próprio diverge da peça que ela julga.

Limites novos (non-blocking da 11ª):
- **`hooksPath` apontando para outro checkout.** O ✗ «não há pre-merge-commit ao lado» é verdadeiro, mas rodar o `install-onion-githook.sh` não o cura, porque ele só grava em `<alvo>/.githooks`.
- **Aviso do commit durável.** Ele identifica o pre-commit pela marca do cabeçalho, então o hook mesclado sem a marca recebe um aviso falso, só no stderr, sem efeito no rc.
- **`write-tree` sem caso.** A falha fechada do `write-tree` não tem caso na bancada, e quando o t1 falha a mensagem diz «o gate corrigiu o índice».

## 12ª passada (só o delta da cura, 72c3db3c0)

O cenário fecha: o verify do commit pai dava rc 1 no alvo com o hook mesclado sem a marca, e o novo dá rc 0. Não houve
bloqueante. Ficam dois limites:
- **Verify chamado por symlink.** Ele não acha o instalador, e a checagem do pre-merge-commit ao lado vira NÃO
  verificado (fail-open dito). O instalador chama o verify pelo caminho real, e não se conhece symlink dele.
- **Asserção do m28b.** O m28b prova a ausência do ✗, não que a checagem rodou. A prova de que ela roda fica com o m28
  intacto e com o `record_fail` da marca.
