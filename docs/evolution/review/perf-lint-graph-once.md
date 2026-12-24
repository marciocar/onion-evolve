---
branch: perf/lint-graph-once
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 3d7f5311358a368df3591ef52075d87647966de348e75b0f0c4a2d96ce1450ab
reviewed_code_sha256: e717dd889de1cbbe3dbf2137e4fdbcc6bde539ee45743712a390bda6a53ca70f
reviewed_head: e57ca855494422973e3cd6735deae48803d138c8
findings_total: 36
findings_real: 36
findings_blocking: 10
tokens: 396252
duration_min: 33
findings_fixed: 32
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três refutadores isolados no notebook, só leitura: um para o lint, um para a checagem rápida e um, sem contexto anterior, para a árvore junta; o último reprovou a árvore junta e aprovou os três deltas seguintes, até o 54a608bb, e a linha da bancada no e57ca855, já sobre a main c38dac30"
nota: "duração arredondada, somada das rodadas; os tokens não incluem o refutador da checagem rápida, que não foram medidos; a bancada roda na guarda da ponta, desde o c38dac30, e não nos commits, que são checkpoint declarado"
---

# Passada adversarial: `perf/lint-graph-once`

## O que muda

- As duas regras de paridade de grafo abrem um leitor por corpus e um radar por grafo. O lint inteiro cai de 131,2 para
  116,3 s (medianas locais). Vereditos, mensagens e rc são os de antes, comparados um a
  um em 1420 grafos; a exceção, a favor, está nos limites.
- A família `preflight_quick` não vaza mais variável do ambiente para as chamadas que testa, e ganha a linha dela na
  tabela de tempos.
- A `session_beacon` roda no WSL o caso que ali era sempre pulado.

## Achados

| Rodada | Achados | Bloqueiam | Curados |
|---|---|---|---|
| Lint (KG-vps-489) | 14 | 5 | 14 |
| Checagem rápida (KG-vps-485) | 6 | 1 | 6 |
| Árvore junta | 5 | 1 | 3 |
| Delta da cura | 2 | 0 | 0 |
| Guarda completa no a1abde98 | 1 | 1 | 1 |
| Delta 65b5b118 | 2 | 0 | 2 |
| Delta 54a608bb | 1 | 0 | 1 |
| Checagem rápida na base nova | 2 | 2 | 2 |
| Linha da bancada e este resíduo | 3 | 0 | 3 |

O bloqueante da árvore junta: em locale multibyte, o `read` do bash engole o NUL depois de um byte UTF-8 incompleto. Um
grafo com esse id deslocava os registros, e o HARD do corpus inteiro virava NÃO MEDIDO. A leitura passou a `LC_ALL=C`,
com caso e mutante; o mutante reproduz o defeito e morre só em locale multibyte, como deve.

O bloqueante da guarda completa escapou das três leituras: com o motor morto depois do primeiro separador, a paridade
lia a saída cortada e culpava o grafo. A `kg_status_factor` o pegou; saída sem os dois separadores volta ao caminho antigo.

O último delta perguntou se o maior grafo ganhou em relação à main. Ganhou: 1,59 s na main e 1,20 s no ramo, medianas de
oito rodadas alternadas numa máquina carregada.

A checagem rápida achou dois defeitos no caso novo da bancada: o motor de mentira fechava o cano cedo e parecia um mutante
sem controle. Virou bash puro, numa linha só da bancada, que entrou no commit e57ca855 e passou por releitura
isolada, aprovada: `kg_view` 15, `mutant_positive_control` 7 e `shell_pipefail_robustness` 13, sem falha.

## Limites declarados

- O caso `byte` da paridade precisa do locale `C.UTF-8`. Num host sem ele, o mutante deve sobreviver e a família reprovar pela
  falta do locale, não por defeito (inferido, não medido).
- Duas diferenças para a versão antiga, ambas a favor. Grafo na raiz com «=» no nome não engole mais a lista: os grafos
  seguintes, antes pulados em silêncio, passam a ser julgados, e aí stdout e rc mudam. E some um aviso do bash no stderr.
- A `baton_pulse` rodada neste ramo ainda abre sessões reais do Claude: a cura é a do ramo `fix/sac-1626-timer-opens-session`.
