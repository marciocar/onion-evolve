---
branch: fix/stop-hooks-textless-turn-sac987
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: pendente
reviewed_head: 6c0419218
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 45000
duration_min: 33
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: "subagente isolado, não-fork, revisão do commit 6c0419218 (turno aberto pela campainha, origin.kind channel)"
nota: "tokens e duração aproximados, informados pelo condutor"
---

# Passada adversarial: `fix/stop-hooks-textless-turn-sac987`

## O que muda

- `.claude/hooks/lib/transcript-tail.py` (`is_prompt`) e a leitura sem a lib em `rule-title-in-prose.sh` e `stop-superacao-guard.sh`: o row user isMeta aberto pela campainha (`origin.kind == "channel"`) abre turno, como o de outra sessão (`"peer"`). Antes só o `peer` abria, e o turno só de ferramentas julgava o turno anterior (rc 2). Medido em 12 aberturas por channel nos transcripts reais.
- `.claude/validation/lint-selftest.sh`: casos (t9) e (t10) em `rule_title_textless_turn` e (s31) e (s32) em `stop_superacao_guard`, com fixture de channel e mutante que volta a só `peer`; âncoras de (t8), (s29) e (s30) atualizadas.

## Achados

Revisão isolada do 6c0419218: 3 reais, 0 bloqueantes, aprovado.
1. A row channel ou peer no meio do turno esconde o texto anterior. Medido 0 casos em 4 transcripts. Limite.
2. Os mutantes de (t9) e (s31) não mutam o `is_prompt` da lib. Não bloqueia: o revert da lib foi medido fora da bancada e derruba os dois casos.
3. Um `origin.kind` `task-notification` com isMeta true cairia em falha fechada. Não bloqueia.

## Mutantes

(t9) e (s31) trocam a leitura nova pela que aceita só `peer`; (t10) e (s32) fazem o mesmo na leitura sem a lib. Evidência: as três famílias (`rule_title_textless_turn`, `stop_superacao_guard`, `rule_title_in_prose`) deram 90 passaram e 0 falharam, rc 0, rodadas com carga abaixo de 12.

## Limites declarados

- LIMITE: a row channel ou peer no meio do turno esconde o texto anterior. Medido 0 casos em 4 transcripts.
- Não bloqueia: os mutantes de (t9) e (s31) não mutam o `is_prompt` da lib. O revert da lib foi medido fora da bancada e derruba os dois.
- Não bloqueia: o `origin.kind` `task-notification` com isMeta true cairia em falha fechada.
