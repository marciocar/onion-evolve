---
branch: fix/kg-adapter-capabilities-first
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: "pendente: o core roda o refutador isolado sobre o head da branch; esta sessão não revisou a si mesma"
---

# Passada adversarial: `fix/kg-adapter-capabilities-first`

> Preencha o frontmatter: os campos numéricos são números (0 = não medido, dito em `nota:`); `verdict` é um
> de: APPROVED FIXED REJECTED REJECTED_AND_FIXED NO_FINDINGS; `elenxo` é true ou false. `reviewed_diff_sha256: pendente` fica: o pr-finalize carimba.
> `reviewed_head` é o commit que o refutador LEU: código escrito depois dele faz o carimbo recusar (re-revise e troque o head). Commite o código ANTES de pedir a revisão.
> `findings_blocking` = quantos dos reais BLOQUEIAM (0 ≤ blocking ≤ real); o resto é LIMITE e vai em
> `## Limites declarados`. Aqui 0 quer dizer "nenhum bloqueia": se a passada não triou, APAGUE a linha
> (ausente = não triado). Régua: `.claude/commands/common/prompts/review-triage.md`.
> Confira com `bash .claude/validation/review-artifact-check.sh --schema <este arquivo>`. Apague este bloco.

## O que muda

- `.claude/utils/task-manager/adapters/kg.py`: `kg_store` e `yaml` carregam em `load_store()`, chamada no `main()` depois do
  `--capabilities` e da recusa de verbo desconhecido (SAC-1191). Verbo real sem a kg-ssot segue rc 2 com a mesma mensagem.
- `.claude/validation/task-manager-kg-bench.py`: caso `(novendor)` numa árvore sem `vendor/kg-ssot` (`--capabilities` rc 0 com
  a lista declarada, REGRA 104 verde, `item.list` rc 2 sem traceback); o caso reprova o `kg.py` de origin/main.
- `.claude/validation/lint-selftest.sh`: piso da família `task-manager-kg` 15 casos / 35 mutantes.
- `.claude/utils/task-manager/adapters/kg.md`: a prosa diz que o `--capabilities` responde sem o vendor.

## Achados

## Mutantes

Da sessão de execução (não do refutador): três mutantes novos mordem o `(novendor)` — import de volta no topo do
módulo (rc 1, traceback), `load_store()` antes do `--capabilities` (rc 2) e verbo real sem `load_store()` (rc 1,
AttributeError). Bancada: 15/15 casos, 35/35 mutantes, cópia limpa verde.

## Limites declarados
