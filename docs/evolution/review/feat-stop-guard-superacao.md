---
branch: feat/stop-guard-superacao
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: ad167c795f631cdab1bbab471691f97deff1919ad07c85ff2edb1aa4f657d0b8
reviewed_code_sha256: 61c02531891beb73494556882534b93399632c682099bd4eb5a444901158417c
reviewed_head: e00a574e9
findings_total: 17
findings_real: 17
findings_blocking: 0
findings_fixed: 10
verdict: FIXED
elenxo: true
elenxo_isolado: true
tokens: 435000
duration_min: 34
reviewer: "refutador isolado em quatro passadas (subagente general-purpose opus, cópia clonada em mktemp -d, só leitura fora da pasta própria, sem o raciocínio do autor, mandato de achar falso positivo), hook exercitado pelo --judge sobre o corpus real de 1348 turnos e por stdin JSON com transcripts sintéticos"
nota: "Guarda de Stop do SAC-760 (defeito nomeado na prosa sem proposta de superação). As três passadas aprovaram com limites, sem bloqueante. A 1ª achou cura dita com verbo fora da lista e o cabeçalho «Proposta:» que só contava como marca local; a 2ª achou que as marcas novas, largas demais, deixavam passar defeito aberto; a 3ª achou que três marcas estreitadas não tinham catraca. A 4ª passada (sonnet) leu só o b117cffd4, que acrescenta os casos (s19) a (s21) pedidos pela 3ª, e aprovou com uma nota de rigor. Uma 5ª passada mínima conferiu o 8b27f54b9, que só tira do grafo uma barra invertida que quebrava o YAML, e aprovou. Uma 6ª passada mínima conferiu o d110c8c08 (o grafo cumpre o contrato KG-SSOT: trace e provenance na decision, label abaixo de 280 caracteres) e aprovou. Uma 7ª passada mínima conferiu o e00a574e9 (o mutante do (s12) sem conjunto multibyte, que o pré-voo do runner acusou) e aprovou, com 45/0 nas duas famílias."
---

# Passada adversarial: `feat/stop-guard-superacao`

## O defeito, medido

Em 03/12 a sessão do core disse ao maestro «O ponto fraco é o que acabei de gerar: cada nó tem só o título, uma casca»
e parou no diagnóstico (card SAC-760). A regra de trazer a superação vivia em duas memórias. O hook
`stop-superacao-guard.sh` barra uma vez o fim desse turno, com a instrução de trazer as opções medidas.

## O que muda

- `.claude/hooks/stop-superacao-guard.sh`: o hook, com o modo `--judge` usado na medição do corpus.
- `.claude/settings.json`: o registro no `hooks.Stop`, com `timeout: 10` e sem `onFailure` (falha aberta).
- `.claude/validation/lint-selftest.sh`: a família `run_stop_superacao_guard_selftests`, com 21 casos e 21 mutantes (42/0).
- `docs/evolution/research/guard-stop-superacao-2026-12/`: o grafo da forja (defeito, medição, decisão, tetos).
- `docs/onion/graph/memory-mechanisms-2026-11.kg.yaml`: o nó `A_STOP_SUPERACAO_GUARD` CONSTRAINS `P_OWN_EVERY_DEFECT`.

## Achados

| Passada | Achado | Severidade | Desfecho |
|---|---|---|---|
| 1ª | cura dita com «fechei», «reenviei», «fix» barrava | médio | curado |
| 1ª | negações «zero», «não existe», «nada está quebrado» barravam | médio | curado |
| 1ª | o turno 1150 (cabeçalho «**Proposta:**» longe do defeito) era falso positivo | médio | curado: o cabeçalho virou bloco global |
| 1ª | marca local espúria (#N, SAC-N) aprova defeito aberto | médio | limite declarado |
| 1ª | «houve» solto negava um defeito afirmado | nota | curado |
| 1ª | JSON que não é objeto saía com rc 1 e traceback | nota | curado |
| 2ª | `fix\w*` casava «fixo», «fixture» | limite | curado |
| 2ª | «fechado», «removido» sem sujeito valiam como cura | limite | curado |
| 2ª | «por isso:» é conector causal | limite | curado: saiu da lista |
| 2ª | `peg\w*` negava «pegou um defeito» | limite | curado |
| 2ª | «não achou o defeito … segue em produção» passa | limite | declarado |
| 2ª | lookahead de nome de arquivo engole «defeito.Ninguém» sem espaço | limite | declarado |
| 2ª | cláusulas novas sem caso na bancada | limite | curado em parte (s18) |
| 2ª | falso positivo de entrega a sessão nomeada e de relato upstream | limite | «entreguei» curado; upstream declarado |
| 3ª | três marcas estreitadas sem catraca | baixa a média | curado: (s19) a (s21) |
| 3ª | cura na voz passiva («foi fechado no merge») volta a barrar | baixa | declarado: é o custo de fechar o falso negativo |
| 4ª | cada caso novo cobre uma forma («removido», «pegou»), não a família («removeram», «pegaram») | baixa | declarado |

## Mutantes

Cada caso da família roda contra a cópia limpa e contra um mutante que reverte a cláusula. `_prove_mutation` exige
que o mutante tenha sido aplicado e que o caso reprove nele. As quatro passadas reproduziram 20/0, 34/0, 36/0 e 42/0 nas
versões que leram; a versão final dá 42/0.

## Limites declarados

- Falso positivo medido: 3 de 1348 turnos finais da semana (0,22%). Bloqueios: 6, sendo 3 acertos (entre eles o caso do SAC-760).
- A guarda lê só palavras: não vê sinônimos de defeito e aceita qualquer marca local, mesmo um número de PR que não é a cura.
- Confere que as opções existem, não que foram medidas. Olha só a última resposta com texto.
- Cura na voz passiva ou sem palavra-marca barra uma vez. O custo é um re-turno, porque a guarda barra uma vez por turno.
