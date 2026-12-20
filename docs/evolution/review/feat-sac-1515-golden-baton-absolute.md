---
branch: feat/sac-1515-golden-baton-absolute
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 9e5e4543aa89e36865f09740f5b25348b242c85bda5766964aabd91123cce7b1
reviewed_code_sha256: 40623070fbc4442a3f4deadd451524333be81c33be9c580fc2749e33ca525bdb
reviewed_head: 67fdbfe51
findings_total: 9
findings_real: 6
findings_blocking: 0
tokens: 85000
duration_min: 30
findings_fixed: 2
verdict: FIXED
elenxo: true
reviewer: sonnet (2 passadas isoladas, mktemp, só leitura)
nota: "1ª passada sobre da4d8e59f; 2ª só sobre o delta da4d8e59f..67fdbfe51"
---

# Passada adversarial: `feat/sac-1515-golden-baton-absolute`

## O que muda

Um gancho comum (`.claude/hooks/lib/golden-baton-arm.sh`) entra depois do veto de 7 guardas PreToolUse e libera o ato da sessão principal quando `.claude/utils/orchestration/golden-baton.sh` confirma a concessão «batuta dourada» vigente. Cada liberação vai a um ledger 0600 fora do repo. Ficam vetados segredo, estado da batuta, recibos do ciclo, memória injetada, deny do harness e subagente.

## Achados

1ª passada (APROVADO, 0 bloqueante): fail-open, regressão sem concessão e mutantes vacuosos não achados (`lint-selftest --families golden_baton,pretooluse_veto`: 405/0).
- (non-blocking, CURADO em 67fdbfe51) o ledger deixava passar o valor de `Authorization:`, `-u usuário:senha` e `-p<senha>`; caso novo na família golden_baton, mutante (regras novas removidas) reprova.
- (non-blocking, CURADO em 67fdbfe51) a cláusula 13 da doutrina não declarava que a concessão é forjável pelo mesmo usuário Unix; agora declara o teto.
- (non-blocking, LIMITE) cobertura: sem caso dourado para `cycle-receipt-guard` e `deny-mirror` (fora do gancho por código).
- (non-blocking, LIMITE) a regex de exclusão por palavra («batuta», «pode rodar») pode manter o veto num comando legítimo; direção segura.

2ª passada (APROVADO, 0 bloqueante), só no delta:
- (non-blocking, LIMITE) variações que vazam: `-ua:b` colado, `-p senha` separado, `sshpass -p`, `-b sid=`.
- (non-blocking, LIMITE) cabeçalho sem aspas consome o resto da linha no ledger (perde evidência, não vaza).
- custo quadrático da regra genérica `token|secret…` é anterior ao delta (2,55 s antes × 2,42 s depois em 8000 caracteres).

## Mutantes

7 mutantes (um por guarda, a linha do gancho apagada): o caso «libera» reprova em todos. 3 de limite (subagente, «batuta» simples, marca do MOAT). 1 novo: regras de redação removidas → «o ledger redige Authorization, -u e -p» reprova.

## Limites declarados

- Camada de conformidade, não fronteira de segurança: a mesma conta Unix pode forjar `grants.tsv` por escrita que a guarda textual não reconhece (`python3 -c`); declarado na cláusula 13.
- A promessa de não liberar o estado da batuta depende do `pretooluse-moat-gate.sh` registrado ao lado (o `ONION_GOLDEN_NEVER` vale dentro do hook).
- Não medido: se o payload PreToolUse de um colega de time ou agente de fundo traz `agent_id` no harness real; sem ele, herdaria a dourada.
- A redação do ledger cobre padrões comuns, não todo segredo; truncar antes de redigir (4096) tiraria o custo quadrático: melhoria futura.
- `gh pr merge` direto com a dourada contorna a recusa do caminho verificado para PR que muda a própria batuta: decisão do maestro, dita no PR.
