---
branch: fix/stop-hooks-textless-turn
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: b9dba30b38315f46b6763e03ba98bad4a2c4cad45af9b8e4295bd4c20d804636
reviewed_code_sha256: 2240e716741998cc11fc0490fdde01848ac327ca242450048c3f8b49a597f87e
reviewed_head: c3b3f3b81
findings_total: 15
findings_real: 11
findings_blocking: 1
tokens: 373816
duration_min: 10
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "subagente opus isolado, não-fork, quatro passadas (40c3c4779, d0d9203ca, 7e8d57370 e c3b3f3b81), prompt neutro sem a conclusão do autor"
nota: "tokens e duração somam as quatro passadas do refutador (94056 + 97846 + 101270 + 80644 tokens; 2,4 + 3,2 + 2,8 + 1,6 min); a passada do condutor não foi medida"
---

# Passada adversarial: `fix/stop-hooks-textless-turn`

## O que muda

- `.claude/hooks/lib/transcript-tail.py`: `is_prompt` (o pedido que abre o turno: row user que não é tool_result, não é resumo de compactação, não é «Stop hook feedback», e não é isMeta salvo a mensagem de outra sessão, origin.kind == "peer") e `turn_text` (o texto do assistente do turno corrente, "" num turno só de ferramentas).
- `.claude/hooks/rule-title-in-prose.sh` e `.claude/hooks/stop-superacao-guard.sh`: julgam `turn_text`, e a leitura sem a lib aplica o mesmo critério. Antes, num turno sem texto, julgavam o texto do turno anterior.
- `.claude/validation/lint-selftest.sh`: (s22) a (s30) em `stop_superacao_guard` e a família `rule_title_textless_turn` (t1) a (t8), cada caso com mutante.

## Achados

1ª passada (40c3c4779), 3 reais, 0 bloqueantes:
1. O resumo da compactação automática (isCompactSummary) no meio do turno era tomado como pedido. Curado no d0d9203ca, com os casos (s25) e (t4).
2. Faltavam casos na bancada: isMeta na leitura sem a lib, «Stop hook feedback», o caminho de leitura inteira por teto. Curados o 1º e o 3º: (s26), (t5), (s27) e (t6). O «Stop hook feedback» fica como limite.
3. O cabeçalho da lib estava defasado. Curado.

2ª passada (d0d9203ca), 4 reais, 1 bloqueante:
1. **Bloqueante:** compactação ociosa seguida de turno aberto por outra sessão e só de ferramentas julgava o turno anterior. Curado no 7e8d57370, que fez a causa (o 2) abrir turno.
2. A mensagem de outra sessão chega como isMeta com origin.kind == "peer" e abre turno, mas o is_prompt a ignorava. Curado: (s28), (s29), (t7) e (t8).
3. Os Stop hooks irmãos (merge-precheck, baton-dispatch) não tratam outra sessão nem compactação. O comentário da lib foi corrigido; a cura ficou no card SAC-1024 (Stop hooks irmãos), P2.
4. Os casos de teto não exerciam a fronteira nova. Curado: (s27) e (t6) usam o cenário da outra sessão.

3ª passada (7e8d57370), 3 reais, 0 bloqueantes:
1. Um isMeta de origin não-peer no meio do turno não tinha caso, e a lib afrouxada passava verde. Curado no c3b3f3b81, caso (s30).
2. Os irmãos: o mesmo do achado 3 da 2ª passada (SAC-1024).
3. A contagem «16 de 16» vem de uma sessão só. Limite declarado.

4ª passada (c3b3f3b81), 1 real de 5, 0 bloqueantes: a prova contra a lib afrouxada foi avulsa, e não está na bancada como mutante. Limite declarado abaixo.

## Mutantes

(s22) a (s30) e (t1) a (t8) rodam o hook real pelo runner (stdin JSON e transcript) e trocam a leitura nova pela antiga, desligam o reset da leitura sem a lib, usam a fronteira ingênua (`is_turn_start`) ou afrouxam a regra de outra sessão. Todos mordem: as três famílias passam com 82 verdes e 0 falhas.

## Limites declarados

- A exclusão do «Stop hook feedback» não tem caso. Hoje ele chega como isMeta, e a checagem por prefixo é redundante.
- A regra de outra sessão (isMeta com origin.kind == "peer") foi medida em uma sessão só (16 de 16 rows); a mensagem que chega no meio do turno vem como attachment `queued_command`, que não é row user e não corta o turno.
- A prova de que a lib afrouxada (qualquer origin em dict abre turno) derruba o (s30) foi feita numa cópia descartável; o mutante registrado do (s30) afrouxa só a leitura sem a lib.
- Os Stop hooks irmãos (`stop-merge-command-precheck.sh`, `stop-baton-dispatch-guard.sh`) seguem com o critério antigo até o SAC-1024.
