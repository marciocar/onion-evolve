---
branch: fix/cycle-work-hint-phase-form
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: 71c7ad0daac247c0cedd3f172c9cecfbcdf937e2b1d22ff2d8549e6ced342a89
reviewed_code_sha256: 3526d31d95d1579f7b346d7954edbb73127a66debe0839679dfd75ecdd6d6cd6
reviewed_head: 6b71370e7
findings_total: 14
findings_real: 13
findings_blocking: 2
tokens: 263129
duration_min: 17
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "subagente opus isolado, não-fork, três passadas (2625c7f8e, 82ce1b3e6 e 6b71370e7), prompt neutro sem a conclusão do autor"
nota: "tokens e duração somam as três passadas do refutador (95540 + 81055 + 86534 tokens; 6,1 + 3,4 + 7,6 min); a passada do condutor não foi medida"
---

# Passada adversarial: `fix/cycle-work-hint-phase-form`

## O que muda

- `.claude/validation/engineer-cycle.sh`: a dica de `work` cita as formas aceitas (`/engineer:work <CARD> <N>`, «fase <N>» ou o id da subtarefa), e o `work_cover` aceita o número logo depois do id do card, nas formas naturais (`SAC-9: 1`, `` `SAC-9` 1 ``, `#1`, `01`, `<1>`, `1.`, `1ª`). Medido no card do condutor do ciclo (SAC-984): `/engineer:work SAC-984 1` não gerava recibo.
- `.claude/validation/lint-selftest.sh`: casos (w8) a (w13) na família `engineer_cycle`, cada um com mutante; o mutante da (w2) realinhado.

## Achados

1ª passada (sobre 2625c7f8e), 4 reais, 0 bloqueantes:
1. A fronteira antes do card não tinha caso. Curado: (w12) com `OSAC-9 1` e mutante.
2. A exclusão de `.`/`-` depois do número não tinha caso. Curado: (w12) com `1.5` e `2-3` e mutante.
3. Formas naturais não cobriam (`SAC-9: 1`, `1.`, `1ª`, `<1>`). Curado no 82ce1b3e6, caso (w11).
4. Qualquer número logo depois do card conta como fase (`SAC-9 2 arquivos`). Por desenho: limite declarado.

2ª passada (sobre 82ce1b3e6), 6 reais, 2 bloqueantes:
1. **Bloqueante:** sem separador obrigatório, um card vizinho (`SAC-91`, `SAC-901`) cobria a fase 1 do SAC-9. Curado no 6b71370e7: `(?![\w-])` depois do id do card.
2. **Bloqueante:** a bancada não pegava o 1. Curado: caso (w13) com mutante.
3. `\s*:?\s*` dava retrocesso quadrático (50 mil espaços: 57 s). Curado: `\s*(?::\s*)?` (6 ms).
4. Faixas por `..`, meia-risca, travessão e `~` cobriam. Curado.
5. `SAC-9 1,2` (lista sem espaço) deixou de cobrir a fase 1. Limite declarado: lido como decimal.
6. Dígito Unicode logo depois do número cobria. Curado: `\d`.

3ª passada (sobre 6b71370e7), 3 reais de 4, 0 bloqueantes: os três ficam como limites declarados abaixo; o 4º era comportamento anterior, fora do escopo.

## Mutantes

(w8) a forma da dica; (w9) número inteiro; (w10) a dica cita a forma; (w11) formas naturais; (w12) decimal, faixa e o card dentro de outro token (dois mutantes); (w13) card vizinho. Todos mordem: família `engineer_cycle` com 246 verdes, 0 falhas.

## Limites declarados

- Qualquer número logo depois do id do card conta como a fase (`SAC-9 2 arquivos`): o recibo é conformidade, não barreira.
- `SAC-9 1,2` (lista sem espaço) não cobre: lido como decimal; `SAC-9 1, 2` e «fase 1» cobrem.
- Faixa com espaço (`1 - 2`) ou com hífens Unicode raros (U+2010, U+2011, U+2212) ainda cobre a fase 1.
- `~`, meia-risca, travessão e o dígito Unicode da exclusão não têm caso próprio na bancada (o `1..2` protege o `+`).
- `fases 1 e 2` não casa a forma «fase N» (anterior a este card).
