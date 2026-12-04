---
branch: fix/guard-destructive-git-main
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: 4b8936872e3f1c65d240956b7cee369ca3858095e04ba749866bb39e8b875a63
reviewed_code_sha256: 8bcc5726732688ebaf0e3e268ee5c82654a89c1afcd47ce9975030fc5b67199c
reviewed_head: 073f3e9b78b231a853231a96ad8a2069be40c0cc
findings_total: 37
findings_real: 37
findings_blocking: 0
tokens: 595800
duration_min: 29
findings_fixed: 30
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (subagente general-purpose, só leitura, bancada em mktemp -d), seis passadas
nota: "tokens e duração somam da 2ª à 6ª passada (595.800 tokens, ~29 min); a 1ª passada não foi medida. Critério de parada fixado pelo dono da tarefa antes da 6ª: o modelo de ameaça é o acidente (agente cooperativo com cd falho), não o adversário; ofuscação deliberada é limite, não bloqueio."
---

# Passada adversarial: `fix/guard-destructive-git-main` (SAC-666)

## O que muda

- Hook novo `.claude/hooks/pretooluse-destructive-git-guard.sh` (PreToolUse do Bash, `onFailure: block`): exit 2
  quando git destrutivo (reset --hard/--merge, checkout -f, checkout -- ., restore da árvore, switch -f/--discard-changes,
  clean -f sem caminho, stash drop/clear, read-tree -u, checkout-index -f, rm -r da árvore) mira o checkout principal de
  um repo da casa, inclusive com cwd herdado depois de `cd` falho. Subagente (payload com `agent_id`, medido na 2.1.335)
  também é barrado no descarte de caminho nomeado e no `add -A`/`add .` no principal. Worktree e /tmp ficam livres.
- `lib/invocation-lines.sh`: flag `ONION_GIT_DIRS` (emite o diretório de cada git); `git_target` e `canonical_git` passam
  a pular as opções globais com valor na forma com espaço (`--git-dir X`, `--work-tree X`, `--attr-source X`…). Isso
  fecha 11 furos antigos da protect-main (`git --git-dir .git push -f`), medido pelo refutador; nenhuma guarda afrouxou.
- Preâmbulo dos agentes de execução: «git com `-C`, nunca depois de `cd`» (cura 1 do card).
- Família `destructive_git_guard` no lint-selftest (casos a/c/n/r e mutantes) e `veto-onfailure` com 14 vetos.

## Achados

Seis passadas, todas sobre o commit lido e com rc medido em mktemp. As cinco primeiras REPROVARAM; cada achado foi curado
com caso e mutante na família. A 6ª APROVOU (nenhum bloqueante pelo critério do acidente).

- 1ª (8fef19981): pushd/popd/`cd ""`; opção longa abreviada (`--har`); verbos fora do vocabulário (`-c alias`,
  read-tree, checkout-index, rm -r, clean.requireForce=false); pathspec que é o topo (`$PWD`, absoluto, `..`, `**`);
  `mktemp` solto isentava; `--git-dir`/`--work-tree` com espaço; mutantes inócuos. Curados.
- 2ª (27bb449b2): `--attr-source`; `set -e` largo demais; `checkout <árvore> <caminho>` sem `--` (subagente); `cd X &` /
  `cd X |`; `GIT_WORK_TREE`; FPs de popd depois do git, `cd -P`, caminho dinâmico de laço, alias de leitura. Curados.
- 3ª (275d3cb6a): pasta «criada» cuja criação falhou; magia de pathspec (`:!f`, `?*`, `:/**`); FP do `cd X && … &`;
  `set +e`; heredoc; `$HOME` no `-C`. Curados.
- 4ª (43284ab48): o afrouxamento da cadeia por regex deixava `checkout -f`, `clean -fd`, `add .` passarem; `-C .`
  relativo; pasta criada com cd sem guarda. Curados (leitura por split/classify).
- 5ª (b0e68bc4e): `_moved` ignorava escopo e condição (`(cd /tmp); cd /nope; git reset --hard`); cd dinâmico movia;
  `"git"` entre aspas e `sh -c` depois da quebra. Curados.
- 6ª (d058113fd; o delta para 073f3e9b7, uma linha de comentário pedida pela REGRA 106, foi relido pelo mesmo refutador): APROVADO. Limite `bash -lc`/`sh -ec` depois da quebra; FPs conservadores `{ cd /tmp; }`, `case … in
  a) cd …;;`, comentário com `(`.

Corpus: 4.739 comandos Bash dos transcripts do core re-jogados no hook final: 0 veto real na sessão principal e nos
subagentes (os 2 vetos que sobram citam worktrees já apagadas, caddy-svc e prov-scrub).

## Mutantes

Cada cura tem mutante na família `destructive_git_guard` (TAB: velho, novo, arquivo, caso); a bancada os aplica e exige
que o caso caia. Bancada final: `destructive_git_guard,veto_onfailure` 123/0; as 12 famílias que usam a lib
(pretooluse_veto, deny_mirror, moat_gate, update_base_and_deny, adopter_guard, adopter_guard_core, plugin_write_guard,
premodelswitch_guard, pre_push, merge_precheck_stop_guard, merge_dispensa, pr_merge_verified) 2033/0 com a lib final.

## Limites declarados

- É camada de conformidade contra o ACIDENTE, não sandbox contra adversário: script em arquivo, `eval`, outra linguagem,
  `$'\x67it'`, `bash -lc`/`sh -ec`/`bash -o … -c` depois da quebra de uma cadeia de cd, função, alias de shell,
  variável montada de fora do comando não se fecham por análise estática.
- `cd` condicional para pasta que existe (`git fetch && cd wt; git reset --hard`): se o que vem antes falhar, o reset
  roda no herdado. `cd X || return` fora de função. `ln -s` criado no comando. `submodule foreach`.
- Falsos positivos aceitos (barram o seguro): `popd` antes de git; `{ cd /tmp; }`, `case … ;;`, comentário com `(` e
  `if true; then cd /tmp; fi` antes de um cd falho; magia de pathspec fora da lista.
- A regra `~/<nome>` e o members.yaml não se testam na bancada (ela mora em /tmp).
- Curas 1 (só preâmbulo, sem mecanismo) e 3 do card (refutador com ferramentas só de leitura) não foram feitas aqui.
- Fora do objeto, achado pelo refutador: o `_moat_git` do `moat-judge.py` lê `git --git-dir .git push` com `.git` como verbo.
