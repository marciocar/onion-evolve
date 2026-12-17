---
branch: feat/sac-1295-backlog-cure
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: 515a7db78bb37741185f27d2ee4194dd0b27dc8f8bf36c0ba3b9614f86aeb3df
reviewed_code_sha256: fab06457ae630f91303c78adbb991d42fee0a7c9a7069b22552c2a79138a3de4
reviewed_head: ebb2f94ad55104ccb4a43b72efd4d499549de610
findings_total: 11
findings_real: 11
findings_blocking: 1
tokens: 398112
duration_min: 19
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose, cópia git archive em mktemp, só leitura, veredito padrão REPROVADO, régua review-triage colada) em três passadas: f29ccf1f0 reprovou com 1 bloqueio, a1def440b aprovou, 4de684e8c (labels do grafo encurtados) aprovou, ebb2f94ad (citação da KB a docs/analysis/ que não viaja, apontada pelo act-trace do CI) aprovou"
nota: "Antes da passada, o branch-code-reviewer do pre-pr achou 7 pontos; os de subtarefa sem mãe, fechamento sem completedAt (kg), data torta, JSON inválido, teto do gh e --now sem fuso foram curados no d14297338."
---

# Passada adversarial: `feat/sac-1295-backlog-cure`

## O que muda

Triagem verificada do backlog (488 abertos reais, nada fechado, 69 propostas com evidência) e o freio de entrada:
`--origin` obrigatório no `item.create`, freio por saldo de 7 dias para card `[core]` de achado ou ideia em P3/P4,
`item.archive` recusa card aberto sem `--allow-open`, saldo semanal no pulso da batuta, KB e nó de decisão.

## Achados

1ª passada (f29ccf1f0), REPROVADO, blocking=1 non_blocking=6:

1. (blocking) `backlog-balance.py` `_now()` lia `BACKLOG_BALANCE_NOW`; uma data futura esvaziava a semana 0 e soltava o
   freio sem rastro no card. **Curado no a1def440b**: o gancho saiu, `--now` só vale com `--issues` (rc 2 sem ele).
2. (non-blocking) a bancada prova a seção do pulso isolada → limite declarado na KB.
3. (non-blocking) `--replaces` não conferido → limite declarado na KB.
4. (non-blocking) `--parent` ou `--state` fora de Backlog ficam fora do freio → limite declarado na KB.
5. (non-blocking) collect e task mandavam buscar «sem flag», o que agora recusa sem `--origin` → **curado** (texto passa `--origin`).
6. (non-blocking) cabeçalhos com 230 visíveis e 870 em 30 dias → **curado** (229, 821 em 28 dias).
7. (non-blocking) cache de 1 h sem provider → limite declarado na KB.

2ª passada (a1def440b), APROVADO, blocking=0 non_blocking=1:

8. (non-blocking) uma medida manual com `--exe` falso alimenta o cache que o freio lê por até 1 h (já existia antes da cura).

3ª passada (4de684e8c, só os dois labels encurtados para o contrato KG-SSOT), APROVADO, blocking=0 non_blocking=2:

9. (non-blocking) o label do nó de decisão diz «substituindo outro» sem o nome da flag → limite abaixo.
10. (non-blocking) o label não diz que o freio só alcança card sem mãe e em Backlog (o anterior também não) → limite abaixo.

O kg-contract-check rodou na worktree (rc 0, conforme); na cópia isolada sem .git ficou NÃO MEDIDO.

4ª passada (ebb2f94ad, só a linha da KB que citava o relatório em docs/analysis/), APROVADO, blocking=0 non_blocking=1:

11. (non-blocking) a KB não nomeia mais o script nem o relatório → limite abaixo.

## Mutantes

Bancada create-search: 31/31 casos, 38/38 mutantes (2 novos: «relógio por ambiente» e «--now ao vivo aceito»).
Linear-archive: 30/30 casos, 30/30 mutantes. Backlog-triage: 5/5 casos, 9/9 mutantes. Rodadas pelo refutador na cópia isolada.

## Limites declarados

- O `--replaces` não se confere: o id não é lido nem fechado, e a prova é a linha «Substitui» no corpo.
- Card com `--parent` ou com `--state` fora de Backlog não passa pelo freio, qualquer que seja a origem.
- O cache de 1 h não distingue o provider nem guarda a fonte da medida: uma medida manual com `--exe` também alimenta o freio até vencer.
- A bancada prova a seção do pulso isolada, não que o pulso a chama.
- A saída por substituição é a flag `--replaces <id>` do item.create.
- O freio só alcança card sem mãe e em estado Backlog; executável sem item.list declara LACUNA e não freia.
- No core, o caminho do relatório está no `trace` do nó `D_BACKLOG_INFLOW_BRAKE_1217`.
