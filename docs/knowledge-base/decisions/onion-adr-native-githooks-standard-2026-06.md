---
title: 'ADR — git hooks NATIVOS (core.hooksPath) são o padrão Onion de pre-commit; husky/lefthook são opcionais do adotante'
date: 2026-06-27
type: adr
status: aceito
decision-scope: adoption / dev-tooling / standardization
supersedes: none
deciders: maestro + sessão de evolução
context_freshness: 2026-12-15
related:
  - ../../.githooks/pre-commit (o hook nativo que o core já dogfooda)
  - ../../.claude/utils/adopt/githook-pre-commit-onion.tpl (template shippado a adotantes)
  - ../../.claude/utils/adopt/githook-pre-merge-commit-onion.tpl (o merge sem conflito passa pelo mesmo gate)
  - ../../.claude/utils/adopt/install-onion-githook.sh (helper que provisiona no alvo)
  - ../../.claude/utils/adopt/durable-commit.sh (conclui o merge pendente do --update com os hooks ligados)
  - ../../.claude/utils/adopt/vendor-branch.sh (deixa o merge do --update pendente)
  - ../../ops/verify-adopter-gate.sh (prova do gate no adotante; recusa com merge pendente)
  - ../../.claude/commands/meta/adopt.md (/meta:adopt — Fase 3 passo 6)
  - ../evolution/inbox/_processed/2026-06-27-adopt-legacy-husky-precommit-enoent.md (sinal de campo que originou)
  - ../knowledge-base/frameworks/gitflow-patterns.md (motor GitFlow)
  - onion-adr-adopt-to-not-impose-2026-06.md (princípio: adotar sem impor)
---

# ADR — git hooks nativos como padrão Onion de pre-commit

> **Status: ACEITO.** Nomeia o padrão que o core **já dogfooda** e o estende aos adotantes via
> `/meta:adopt`. Implementação concreta no mesmo loop (template + helper + passo na Fase 3 +
> cobertura de selftest). Husky/Lefthook permanecem **opções do adotante**, não padrão.

## Contexto

A adoção de um adotante legacy (2026-06-27) bateu num atrito reproduzível: o projeto usa
**husky v8 + lint-staged**, e a worktree de instalação (`onion/adopt`) não tem `node_modules` → o
pre-commit invoca `prettier`/`eslint` ausentes → **`ENOENT`**, `lint-staged` reverte, o commit da
adoção **não acontece**. 2º adotante a bater nisso. Sinal de campo:
`docs/evolution/inbox/_processed/2026-06-27-adopt-legacy-husky-precommit-enoent.md`.

A investigação "husky ainda faz sentido em 2026?" revelou o quadro real:

- **O core onion-evolve NÃO usa husky.** Usa git hook **nativo**: `.githooks/pre-commit` (bash puro)
  ativado por `git config core.hooksPath .githooks`. Zero dependências; Onion nem é projeto npm.
- **Husky** (não depreciado, mas v8 desatualizado no alvo) existe essencialmente para **registrar**
  hooks — trabalho que o `core.hooksPath` (git ≥ 2.9) faz **nativo, de graça**. Acopla o hook ao
  runtime Node (a causa-raiz do ENOENT).
- **Lefthook** (binário Go) traz paralelismo/config única, mas **adiciona uma 3ª ferramenta** ao stack
  e **não** resolve o ENOENT da worktree se instalado como devDep npm (mesma classe). Otimização
  local de um projeto, não padrão de ecossistema.

## Decisão

**O padrão Onion de pre-commit é o git hook nativo (`core.hooksPath` + diretório versionado
`.githooks/`).** É o que o core já roda; `/meta:adopt` passa a **shippar e recomendar** o mesmo padrão
aos adotantes.

Critérios que pesaram (pedido do maestro: **máxima padronização + alinhamento à estratégia Onion**):

| Critério | Husky | Lefthook | Nativo (`core.hooksPath`) |
|---|---|---|---|
| Dependências extras | Node + pacote | binário Go | **zero** (git nativo) |
| Funciona sem node_modules (worktree) | ❌ | ❌ se npm devDep | ✅ (degrada gracioso) |
| Já dogfoodado pelo core | não | não | ✅ |
| Um padrão único core↔adotantes | não | não | ✅ |
| Adiciona ferramenta ao stack Onion | — | sim | não |

O hook nativo é o **mais padronizado** (um mecanismo só, core e adotantes) e o **mais alinhado à
estratégia** (framework não-npm, mínimo de dependências, dogfood como padrão master).

## Implementação

1. **Template** `.claude/utils/adopt/githook-pre-commit-onion.tpl` — espelha o `.githooks/pre-commit`
   do core e encadeia o `lint-staged` do projeto **com degradação graciosa**: roda o lint Onion (se
   presente) → roda `lint-staged` **só se** `node_modules/.bin/lint-staged` existe (senão pula, nunca
   ENOENT).
2. **Helper** `.claude/utils/adopt/install-onion-githook.sh <DEST>` — provisiona o template em
   `<DEST>/.githooks/pre-commit` (never-clobber → sidecar `.onion`), detecta husky e **avisa migração**,
   seta `core.hooksPath .githooks` **só se UNSET** (never-clobber do hooksPath do adotante). Idempotente.
3. **/meta:adopt Fase 3** (Procedimento pós-cópia, passo 6) chama o helper. **Fase 2c** mantém o aviso
   `--no-verify` como paliativo do 1º commit, apontando o nativo como cura de raiz.
4. **Cobertura** `lint-selftest.sh: run_githook_selftests` — exercita os cenários (absent/sidecar/
   husky-detect/hooksPath-never-clobber/idempotente).
5. **pre-merge-commit** (2026-12-08, SAC-1023): o `git merge` sem conflito chama o pre-merge-commit, e não o
   pre-commit (githooks(5)), então o gate não rodava nesse caminho. `.githooks/pre-merge-commit` (cópia de
   `githook-pre-merge-commit-onion.tpl`) roda o pre-commit irmão e para o merge se o gate mudar o índice (o git
   gravaria a árvore de antes); o helper o provisiona com o mesmo never-clobber, e as provas do gate
   (`prove-gate-blocks.sh`, `verify-adopter-gate.sh`) recusam o hook presente e não executável. O hook leva o
   trampolim de worktree dos irmãos e exporta `ONION_PRE_MERGE_COMMIT=1` (nesse hook o git ainda não gravou o
   `MERGE_HEAD`). Cobertura: `run_pre_merge_commit_selftests`.
   - **Merge do `--update`, sem hook pulado** (decisão do core, 2026-12-14): o `vendor-branch.sh` faz
     `merge --no-commit --no-ff` e o merge fica PENDENTE (`MERGE_HEAD`, delta do framework no índice); o
     `durable-commit.sh` o conclui com os hooks ligados (pre-commit sobre o delta inteiro, commit-msg), nunca troca
     de branch com merge pendente (exit 4; `checkout -b` apagaria o `MERGE_HEAD` calado) e não sai «nada a
     commitar» com o merge pendurado. Merge que falha sem conflito (untracked que seria sobrescrito) é exit 15,
     nunca «nada a mergear». A 1ª versão (`--no-verify` + marca de gate adiado) caiu na passada isolada: o gate
     adiado não via o merge, que já estava no HEAD.
   - **O `lint-staged` fica fora de TODO commit de merge** (decisão do core, 2026-12-14): o pre-merge-commit
     (`ONION_PRE_MERGE_COMMIT=1`) e qualquer commit com `MERGE_HEAD` pulam o `lint-staged` do adotante, declarado com o
     sha; o `lint-artifacts` e o commit-msg rodam sempre. O `lint-staged` julga e formata o que você stageou, e o
     delta de um merge é trabalho já gateado na origem; é o padrão de mercado (husky e lint-staged não instalam
     pre-merge-commit). Medido: `prettier --write` com a config de um adotante real reescreveria 613 de 662 arquivos
     md/json/yml do `.claude/` vindos do `--update`, e o mesmo em todo `git merge develop` depois (a 1ª regra, só
     pelo sha da `onion/vendor`, caiu na 2ª passada por isso). **Padrão recomendado ao adotante**: código
     vendorizado fora do formatador, `.claude/` no `.prettierignore` e no ignore do eslint. **LIMITE**: nada que se
     stageie durante um merge pendente passa pelo `lint-staged` (o conflito resolvido à mão, ou qualquer mudança do
     maestro antes de concluir); a rede é o CI do adotante.
   - **PARE com o merge pendente**: o `MERGE_HEAD` fica no `$WORK` (sem farol, o checkout do maestro); conclua ou
     `git merge --abort`, nunca `git checkout <outra>` (sai rc 0 e apaga o merge calado). O `durable-commit.sh` só
     conclui o merge da `onion/vendor` (por sha) sem conflito pendente; merge alheio ou unmerged é exit 4.
     A conclusão usa o MERGE_MSG do helper com `--cleanup=strip`, com o `core.commentChar` do adotante (no `auto`, o «#» que o
     merge gravou; o strip explícito anula o `commit.cleanup=scissors`, e a tesoura sai por ser comentário);
     LIMITE: linha da assinatura do adotante que comece com o commentChar também sai da mensagem.
     Nada mais no fluxo toca o merge pendente: re-rodar o `--update` PARA antes do checkout (rc 2), e a prova de vida
     do gate (`verify-adopter-gate.sh`, cujo commit-sonda + `reset --soft` concluía e apagava o merge) recusa e
     o instalador a ADIA.
   - **Pre-commit de terceiro leva o pre-merge-commit junto para o sidecar**: o pre-merge-commit roda o pre-commit
     ATIVO; quando ele é de terceiro (o do Onion ficou em `pre-commit.onion`), o pre-merge-commit vai para
     `pre-merge-commit.onion`, senão um pre-commit que formata pararia todo `git merge`.
   - **LIMITE: HARD herdado barra merge limpo**: o lint-artifacts julga a árvore inteira, então o adotante que já
     carrega um HARD (o bundle `adopted` nasce com 1) tem também todo `git merge`/`git pull` sem conflito barrado
     até curar o HARD. É o mesmo veto que o commit comum já sofre; o caminho declarado é o mesmo (`--no-verify`
     declarado, nunca calado).
   - **Merge local na default branch é barrado, de propósito, SÓ NO CORE**: o pre-merge-commit chama o pre-commit,
     e o pre-commit do core (`.githooks/pre-commit`, que não viaja) tem a guarda de default branch que barra o merge local na `main` (um `git pull` divergente inclusive). É o que a guarda existe
     para barrar (decisão do core); a mensagem diz o caminho: `git merge --abort`, `git pull --ff-only` para
     atualizar, branch + PR para integrar. O template do adotante NÃO tem essa guarda: lá o merge na default branch
     passa pelo gate (lint) e segue.
   - **Limites declarados** (resíduo em `docs/evolution/review/fix-pre-merge-commit-gate.md`): o commit interno do
     `vendor-branch.sh` roda com `ONION_DURABLE_VERIFY=0`; git < 2.31 não tem `--path-format`; a recusa de estado
     pendente olha só o `MERGE_HEAD`, não `CHERRY_PICK_HEAD` nem `REVERT_HEAD`.

## Consequências

- **+** Um padrão de hook em todo o ecossistema Onion; dor de adoção curada na raiz (não só avisada).
- **+** Dogfood honesto: o Onion recomenda exatamente o que ele próprio roda.
- **−** A migração husky→nativo num adotante existente é **gesto do adotante** (never-clobber não
  desinstala husky nem força `core.hooksPath`): o helper provisiona e **avisa**, mas a troca é manual.
- **Ressalva honesta:** o *mecanismo* fica dependency-free; comandos que o hook chama (eslint/prettier
  via lint-staged) ainda precisam de `node_modules` — daí a degradação graciosa (pula em vez de quebrar).

## Não-decisões (fora de escopo)

- **Não** banir husky/lefthook: adotantes podem mantê-los; o Onion só estabelece o **default** e a
  recomendação. Lefthook segue como escolha legítima de projeto (monorepo grande que queira paralelismo).
- **Não** trocar o mecanismo do core (já usa o nativo; o item 5 só acrescentou o `.githooks/pre-merge-commit`).
