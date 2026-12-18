---
branch: fix/kg-76-scene-slice3
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: d2c594bc836b8f300dd7cd18eb5314b4780611be2c406fadecf8de249efa2524
reviewed_code_sha256: 3a414a46b6a7ff8df16903b5b91b6ef8ee63c592b257279de5e6d57913e52399
reviewed_head: a41c817c196854301a8c30ca41f2e5651338279a
findings_total: 12
findings_real: 12
findings_blocking: 3
tokens: 365980
duration_min: 23
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose novo a cada rodada, sem o contexto do autor, só leitura numa cópia em mktemp, default REPROVADO, triagem da review-triage.md): R1 no PR inteiro, R2 e R3 só no delta"
nota: "Fatia 3 da fábrica 3D do Onion (KG-76). Três rodadas reprovadas; a R3 tinha 1 bloqueio só de texto (a frase do LIMITE do truncado), curado com a frase do próprio refutador em a41c817c1, sem nova rodada, por decisão do maestro de 18/12 pela regra de pausa e escalação depois de 3 rodadas. A R3 leu fef72a1e7; o reviewed_head é a41c817c1, que difere dela só por essa frase da KB."
---

# Passada adversarial: `fix/kg-76-scene-slice3`

## O que muda

- `adapter_baton_pulse.py`: o `.meta` é lido em bytes (fora de UTF-8 → degradado com a lacuna no motivo); retrato sem
  a linha `sha` → degradado; degradado acima do `stale_after` → «stale»; o `stale_after` vem das fontes de adapter
  `baton-pulse` (o menor entre as usadas), não de uma chave fixa.
- `scene_server.py`: falha do adaptador vira «não medido» em 200; porta ocupada e porta fora de 0–65535 → rc 2 sem
  traceback; `sys.dont_write_bytecode`.
- `scene_lint.py`: unknown-kind, empty-match, unknown-class (só kind session), state-color-repeated, duplicate-key,
  `$` do pattern do JSON Schema, flag desconhecida rc 2.
- Comentários dos 5 arquivos da cena em pt-BR; `x_who_pays` do grafo da dissecação corrigido; KB scene-projection.
- Bancada `run_scene_selftests`: casos (v1) a (v12), cada cura com mutante.

## Achados

R1 (PR inteiro, cabeça cb94249fb):
1. (blocking) o adaptador buscava o `stale_after` em `sources["baton-pulse"]`; cenário: cena com a fonte renomeada (o lint aceita) e `.meta` de 2020 → «measured». CURADO em 98e3f9253, caso (v10)/(v10m).
2. (non-blocking) a rede do `/api/state` devolve «não medido» sem atores e sem log. Limite declarado na KB.
3. (non-blocking) o `empty-match` só pega o match vazio literal. Limite declarado na KB.
4. (non-blocking) porta fora de 0–65535 dava traceback rc 1. CURADO em 98e3f9253, caso (v11) com mutante.
5. (non-blocking) a KB dizia que o (v8) mede o servidor. Texto corrigido e limite declarado na KB.
6. (non-blocking) corte dentro da linha `sha` não é detectado. Limite declarado na KB.

R2 (delta 98e3f9253):
7. (blocking) com várias fontes `baton-pulse`, valia a primeira da ordem do YAML; cenário: fonte lenta (86400) ou isca (999999999) antes da de 1200 → retrato de 2 h «measured». CURADO em fef72a1e7: o menor `stale_after` entre as fontes usadas, caso (v12)/(v12m).
8. (non-blocking) a KB falava da fonte no singular. Texto corrigido em fef72a1e7.
9. (non-blocking) o limite do truncado exagerava. Reescrito em fef72a1e7 (e a reescrita gerou o achado 10).

R3 (delta fef72a1e7):
10. (blocking) a frase nova do LIMITE do truncado escondia o corte antes do hash (`sha`, `sha\t`), em que o `.meta` segue valendo. CURADO em a41c817c1 com a frase do refutador, sem nova rodada, por decisão do maestro (18/12).
11. (non-blocking) nenhum mutante fixa o recorte «fontes usadas». Limite declarado na KB.
12. (non-blocking) o filtro aceita float e a comparação só vale para int; o lint barra float. Limite declarado na KB.

## Mutantes

Da bancada (cada um reprova a cura revertida, medido na família scene): v1m a v9 do commit do notebook, v10m (chave
fixa), v11 (sem a conferência da faixa da porta), v12m (primeira fonte da ordem). Do refutador, na cópia: `min`→`max`
morre no (v12); filtro «usadas»→`True` sobrevive (achado 11); `dont_write_bytecode` do servidor sobrevive (achado 5).
Família scene na cabeça fef72a1e7: 109 ✓ 0 ✗ 0 ⊘.

## Limites declarados

- Quando o adaptador falha, o `/api/state` devolve «não medido» sem atores: o visor não marca cada ator como não medido, e a falha não vai ao stderr.
- O `empty-match` confere só o match vazio; match com chave fora do contrato ou que não identifica a linha não é conferido.
- O (v8) mede lint, adaptador e guarda; o `dont_write_bytecode` do servidor não tem mutante.
- Corte dentro da linha `sha` não é detectado; antes do hash, o `.meta` segue valendo.
- O (v12) fixa o mínimo, não o recorte pelas fontes usadas; o filtro aceita float e o lint barra float.
- O caso (r2) depende de navegador headless (passou na VPS, ⊘ no notebook).
