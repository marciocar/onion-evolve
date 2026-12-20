---
branch: feat/kg-129-scene-states-cache
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 991cd7530e54820a588e16b0bf9b00fc76412f33d064ed53b55ef352ecb987c1
reviewed_code_sha256: bd21611cedfa282da458109ddc5266d458501638af07fc815ab6bf37d576ad4a
reviewed_head: 5b8acbba5
rounds: 3
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 5
verdict: APPROVED
elenxo: true
reviewer: core (duas passadas isoladas do ciclo e uma leitura do core, na VPS)
nota: "Três passadas do core. 1ª no head e3fa28f57: APROVADO, 3 reais, 0 bloqueantes, curados no d2a44d8bf. 2ª no delta e3fa28f57..d2a44d8bf: APROVADO, 3 reais, 0 bloqueantes; 2 curados no commit seguinte (o * numa lista e o UTF-8 no 301), 1 declarado LIMITE (o mutante «W/» in t). 3ª do próprio core, só por leitura e sem rodar a bancada, sobre o delta d2a44d8bf..5d03ea981 (sha256 b9d396af, sem o resíduo): APROVADO, 0 achados; a bancada que vale é a do notebook (família scene 154/0, os 9 mutantes do y1m mordem). tokens e duration_min = 0: não somados entre as passadas (2ª: ~45 mil tokens e ~8 min; 1ª não reportada). Rebaseado em 20/12 sobre a main com a fatia 8 (a 9 ainda está no #1950): conflito só na bancada (dois blocos novos no mesmo ponto, mantidos os dois) e na KB (linha de metadados e seção nova, mantidas as duas); o código do servidor é o mesmo; família scene 179 ✓ no head rebaseado."
---

# Passada adversarial: `feat/kg-129-scene-states-cache`

## O que muda

O servidor da cena 3D (`scene_server.py`, KG-129):
- o atalho `/index3d.html` dá 301 para `/3d`, com a query;
- o arquivo do visor vai com ETag forte, gzip a quem aceita (ETag próprio, `Vary: Accept-Encoding`) e `no-cache`;
- o `If-None-Match` igual dá 304;
- o `/api/state` segue `no-store` e diz o estado da tela (`view`: ready, empty, error, com o motivo).

A parte visual (os estados de carga, vazio e erro nos dois visores, com capturas) espera o merge do #1945.

## Achados

| # | Achado | Triagem | Desfecho |
|---|---|---|---|
| 1 | (1ª) O 301 monta o JSON por concatenação, e `?b="x` gera JSON inválido | non-blocking | curado: `json.dumps`, e a sonda confere `moved == Location` |
| 2 | (1ª) O `If-None-Match` só aceita a etiqueta exata: `W/"…"` e `*` dão 200 | non-blocking | curado: comparação fraca (RFC 9110 §13.1.2) e o `*` |
| 3 | (1ª) A sonda não cobre `gzip;q=0` | non-blocking | curado: caso com o corpo cru esperado, e mutante `return True` |
| 4 | (2ª) O mutante `seen == ["*"]` sobrevive: a sonda só testa o `*` sozinho | non-blocking | curado: a sonda manda `*, "a"` e espera 304, com mutante |
| 5 | (2ª) O mutante `"W/" in t` sobrevive | non-blocking | LIMITE: quase equivalente, a etiqueta é hex |
| 6 | (2ª) Com a query em UTF-8 crua (`?b=é€`), o `moved` do JSON sai em mojibake (o `http.server` lê a linha em latin-1) | non-blocking | curado: o `moved` é re-decodificado em UTF-8; o `Location` devolve os mesmos bytes; sonda por socket cru, com mutante |

## Mutantes

Na família `scene` da `lint-selftest.sh`, o (y1m) troca o `scene_server.py` e a sonda tem de ver a diferença:
- atalho, 304, gzip, comparação fraca (W/), `*`, JSON do 301 por concatenação, `q=0` ignorado;
- `*` só sozinho e sem a re-decodificação UTF-8, novos nesta rodada.

A 2ª passada matou à mão os 7 primeiros.

## Limites declarados

- O mutante `"W/" in t` (no lugar do `startswith`) sobrevive: a etiqueta é hex, e um `W/` no meio dela não acontece.
- O 301 com UTF-8 cru não mudava resultado visível (o navegador percent-encoda a URL); a cura só acerta o JSON.
- A 3ª passada (o delta das curas 4 e 6) foi do core, só por leitura, sem rodar a bancada.
- tokens e duration_min ficam 0: não somados entre as passadas (ver `nota:`).
