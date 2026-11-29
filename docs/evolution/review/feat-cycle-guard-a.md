---
branch: feat/cycle-guard-a
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: df0be75d7e4081bac6859745fc70c4c7531ef94db4cd1f89132eb0a52309882b
reviewed_code_sha256: 7944b28a0f50e85735d08bdc3106707d6489a29927d8558a7ff1310176d201a5
findings_total: 8
findings_real: 8
findings_blocking: 2
tokens: 101534
duration_min: 3
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, sem o contexto da conversa, mandato de refutar)
nota: "peça A da trava do ciclo (SAC-589, filha do SAC-577): critério único + aviso no pulso; não toca a lista de guarda do merge (derivada do moat-targets.tsv)"
---

# Passada adversarial: `feat/cycle-guard-a`

## O que muda
- `.claude/validation/cycle-classify.sh` (novo): a fonte única de «importante × trivial». O diff decide, o marcador
  `Trivial: <motivo>` no corpo do PR é o único caminho leve, e o prefixo `docs:`/`chore:` não rebaixa. O modo
  `worktree` classifica uma worktree, procura a sessão de feature e diz se o patch já está na base.
- `.claude/validation/baton-pulse.sh`: a seção «Trava do ciclo» é aviso, nunca bloqueio. Ela entra no sha e no
  `--tsv`, mostra no máximo 8 linhas no markdown e conta como resíduo a worktree antiga ou já na base.
- `lint-selftest.sh`: a família `cycle_classify` tem 11 casos, cada um com mutante. `baton.md` ganha um parágrafo.

## Achados
O refutador isolado rodou o script em repos sintéticos e nas 69 worktrees reais.

1. **BLOQUEANTE, curado.** Uma renomeação virava falso trivial: `git mv .claude/validation/lint.sh docs/lint.sh`
   saía `CYCLE_TRIVIAL`. Agora o diff e o status rodam com `--no-renames`, e a origem conta. Cobre o caso (i).
2. **BLOQUEANTE, curado.** Um caminho não-ASCII dava falso `in-base`: o `core.quotePath` punha o caminho entre aspas
   e com escape, o pathspec não casava, e o `diff --quiet` saía 0. Agora os caminhos vêm crus por `-z` e o pathspec
   é `:(literal)`. Cobre o caso (j).
3. **Curado.** A sessão casava a branch por substring (`feat/m` em `feat/mx`). Agora a regex exige fronteira. Cobre
   o caso (k).
4. **Curado.** O `git status` reescrevia o índice da worktree alheia a cada batida. Agora roda com
   `--no-optional-locks`.
5. **Curado.** A varredura das 69 worktrees levou 24,8 s e não tinha teto total. Agora o teto é de 90 s, e o que
   passa dele vira lacuna nomeada.
6. **Curado.** Saíam como doc: `CLAUDE.md`, `AGENTS.md`, `.github/*.md`, `.codex/`, código `.py`/`.sh` dentro de
   `docs/` e um `./.claude/…` com `./` na frente. Agora tudo isso é maquinaria, e o `./` é normalizado.
7. **Curado.** Um `Trivial:` numa mensagem de commit rebaixava a branch. Agora o marcador só vale no corpo do PR; no
   modo worktree a mensagem só serve para achar o card.
8. **Curado.** Card em branch minúscula (`feat/sac-589-x`) não era visto, e `CHANGE-2046`, `HMAC-256` e `PR-12`
   saíam como card. Agora a branch vai em maiúsculas e as três siglas entraram na lista de exclusão.

O que o refutador tentou e não conseguiu refutar:
- caminho com espaço e aspas;
- exceção em worktree destacada, sem merge-base ou ilegível;
- `in-base` mexendo no índice ou na árvore;
- o contrato do sha e do `--tsv`;
- mutante que não seja load-bearing (conferiu os oito primeiros).

## Mutantes
Os 11 casos da família `cycle_classify`, cada um contra o mutante da linha que ele protege:
- (a) doc;
- (b) `.claude/`;
- (c) `Trivial:`;
- (d) `UTF-8`;
- (e) `members.yaml`;
- (f) sessão;
- (g) `in-base`;
- (h) o aviso do pulso;
- (i) renomeação;
- (j) não-ASCII;
- (k) fronteira da sessão.

## Limites declarados
- O `in-base` é heurística: ele cala uma worktree cujo patch aplica ao contrário sobre a base. Se a base desfez a
  mudança de outro jeito e o patch ainda aplica, o aviso cala. A falha cai do lado do silêncio, e por isso o aviso
  não barra.
- A lista de exceções (o que é maquinaria dentro de doc) é nomeada à mão. O defeito dominante de guarda por lista é
  o vocabulário, e a peça C deve medir os falsos positivos antes de promover.
- No PR, a evidência de sessão é o corpo citar `.claude/sessions/`. Hoje o `/engineer:pr` não escreve isso: o
  dogfood deu 39 de 39 importantes sem sessão citada, e isso é problema do instrumento, não do comportamento. A peça
  C precisa que o `/engineer:pr` ponha a sessão no corpo antes de cobrar.
