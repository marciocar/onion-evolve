---
branch: feat/stop-merge-command-precheck
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: pendente
reviewed_head: 76c3849da
findings_total: 13
findings_real: 13
findings_blocking: 2
findings_fixed: 11
verdict: REPROVADO_E_CURADO
elenxo: true
elenxo_isolado: true
tokens: 234000
duration_min: 14
reviewer: "refutador isolado em duas passadas (subagente general-purpose sonnet, ferramentas só de leitura e git -C, sem o raciocínio do autor, mandato de achar falso positivo), hook exercitado com stdin JSON e transcripts sintéticos"
nota: "Guarda de Stop do SAC-670: o comando de merge ao maestro (pr-merge-verified.sh N --maestro) só fecha o turno com o ops/pr-ready.sh N PRONTO medido no mesmo turno (core-only). 1ª passada REPROVOU com 2 falsos positivos bloqueantes; curados e cobertos por caso com mutante; 2ª passada APROVADO_COM_RESSALVAS, com 4 falsos negativos LIMITE também curados."
---

# Passada adversarial: `feat/stop-merge-command-precheck`

## O defeito, medido

Em 02/12, por volta de 12:40Z, a sessão do core entregou ao maestro «rode `pr-merge-verified.sh 1818 --maestro`»
sem medir antes. O gate recusou porque o CI do head novo ainda nascia (card SAC-670). A regra vivia só como memória
desde 16/11. Na forja, o raio-x (core-only) reproduziu o caso ao vivo:
`FALTA o check exigido selftest-gate não existe no head 02b75190 — cura: espere o CI nascer`.

## O que muda

- `.claude/hooks/stop-merge-command-precheck.sh`: hook de Stop no molde do `stop-baton-dispatch-guard.sh`. Ele faz
  três coisas:
  - recorta o turno pela cauda do transcript;
  - lê o texto do assistente e o `tool_result` do raio-x invocado no turno;
  - confere pelo `gh` o head e o estado atuais.

  O contador anti-laço tem teto de 3. A guarda falha aberta, e diz que falhou, em três casos: transcript ilegível,
  `gh` falho e repo fora do core.
- `.claude/settings.json`: registrado em `hooks.Stop`, com timeout de 20 s.
- `lint-selftest.sh`: família `merge_precheck_stop_guard`, com 27 casos, cada um com mutante.
- Grafo da forja em `docs/evolution/research/guard-merge-command-precheck-2026-12/`. O inventário do harness e o
  índice de leitura do KG foram regenerados.

## 1ª passada (head b845ec934): REPROVADO

| # | Gravidade | Achado | Destino |
|---|---|---|---|
| 1 | BLOQUEANTE | Narrativa com `--maestro` era vetada: «sem --maestro», relato de PR já mergeado e linha de tabela. | Curado. A negação isenta, e um PR MERGED/CLOSED (dito pelo raio-x ou medido pelo `gh`) isenta. Casos m13, m14 e m6. |
| 2 | BLOQUEANTE | Merge de outro repo (`--repo dono/outro --maestro`) era vetado, e o raio-x só mede o core. | Curado. A linha com `--repo`/`-R` de slug diferente de `_PMV_CORE_CONST` fica fora. Casos m15 e m15b. |
| 3 | LIMITE | N em variável ou em laço era vetado. | Curado. O N vem da saída do raio-x. Caso m17. |
| 4 | LIMITE | Raio-x em segundo plano era vetado. | Teto declarado. A mensagem pede primeiro plano. |
| 5 | LIMITE | Um PRONTO antigo vencia uma FALTA posterior. | Curado. A última execução vence. Caso m16. |
| 6 | LIMITE | Crase ou aspas entre o script e o número escapavam. | Curado. Caso m18. Duas linhas, `pode rodar` e `--one-touch-request` seguem no teto. |
| 7 | LIMITE | O ramo do `merge-serial.sh … --maestro` não tem forma real hoje. | Mantido. A palavra por lote do merge-serial está em voo (#1821). Caso m9. |
| 8 | LIMITE | O `gh` com 3 ou mais N podia estourar o teto do hook. | Curado. Orçamento total de 10 s. |
| 9 | LIMITE | Faltavam mutantes para o corte de turno e para a precedência. | Curado nos casos m2b e m16. |

## 2ª passada (head 566350d2f): APROVADO_COM_RESSALVAS

As curas 1, 2, 3, 5, 6 e 8 se sustentaram. `cat` e `sed` do fonte do raio-x não passam como PRONTO. Os slugs do core
em maiúsculas, em URL ou com `-R=` seguem exigindo a medição. Os quatro LIMITEs abaixo são falsos negativos, e foram
curados em 76c3849da:

| # | Achado | Cura e caso |
|---|---|---|
| a | `-R` casava dentro de palavra («CI-R 9»). | Âncora à esquerda. Caso m22. |
| b | O `--repo` de OUTRO comando da linha isentava o merge do core. | O slug é julgado só no segmento do comando de merge. Caso m20. |
| c | Com N em variável, a FALTA (que não traz o N) não derrubava o PRONTO. | Caso m21. |
| d | Um `grep` que citava uma linha PRONTO contava como medição. | Só conta o raio-x invocado (`bash`, `sh`, caminho no início do comando). Caso m19. |

## Depois das passadas: o lint (REGRA 100)

O lint acusou a REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse): o hook viaja e cita
a oficina do core. Fora do core a exigência não teria cura. A cura foi um teste de presença do raio-x: sem ele, o hook
não julga (caso m23). As citações levam o marcador `(core-only)`. Essa mudança veio depois da 2ª passada e não foi
re-refutada. Ela só pode CALAR o hook fora do core, e o caso m23 prova as duas polaridades com mutante.

## Teto declarado (o que a guarda não vê)

- «pode rodar N» sem o comando, `--one-touch-request`, o comando em duas linhas, flag antes do N, e N em variável no
  comando de merge.
- O raio-x em segundo plano: o PRONTO chega em outro turno.
- Uma explicação que cita o comando de um PR ABERTO com `--maestro` afirmado é barrada. A cura custa uma chamada do
  raio-x.
- Um PRONTO forjado por `echo` passa. É uma guarda de conformidade, não de mentira.
- Com `gh` ausente ou falho, o head e o estado não são conferidos.
