---
branch: feat/sac-1521-pulse-host
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: pendente
reviewed_head: e4defed4eae430c9264e8b9bcdc3c9e4d9dfb534
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 82000
duration_min: 99
findings_fixed: 2
verdict: FIXED
elenxo: true
reviewer: refutadores isolados (passada inteira em 7451809ea, passada do delta em e4defed4e)
nota: "a 1ª passada leu origin/main...7451809ea; a cura (casos sn1p e sn1p2) foi lida pela 2ª passada, só o delta; a execução da família baton_pulse vai no recibo do pré-voo do notebook"
---

# Passada adversarial: `feat/sac-1521-pulse-host`

## O que muda

O retrato da batuta (`baton-pulse.sh --snapshot`/`--tsv`) ganha a 9ª coluna `host`: a máquina onde cada sessão roda.
Ela é medida pelo `/proc` do pid vivo (hostname local) ou pelo `host:` do farol da sessão; sem medida, sai vazia.

## Achados

1. (non-blocking, curado) O ramo «peer que declara o próprio `host`» não tinha teste; o mutante `if False: return h`
   sobrevivia. Cura: caso `sn1p`, com o peer `{"host":"x","pid":999999999}` esperando `x`.
2. (non-blocking, curado) A precedência «o peer mede antes, o farol só preenche o vazio» não tinha teste; o mutante sem
   `not s['host'] and` sobrevivia. Cura: caso `sn1p2`, com o farol divergente esperando o hostname medido.
3. (LIMITE) Uma sessão local com pid morto sai com host vazio, mesmo vinda do registro local: conservador, «sem medida, vazio».
4. (LIMITE) O 2º laço de peers (o das pastas de config) não tem mutante próprio, porque as duas linhas são idênticas e o
   `replace(..., 1)` só atinge a primeira.

Nenhum consumidor do retrato quebra: o painel da vps-ops lê só o `.meta`; o adaptador da cena já aceita a coluna
(`OPTIONAL_COLUMNS`); o `diary-beat.sh` lê por posição; o `restart-drain.sh` lê a linha `agent`, que não muda.

## Mutantes

- Da cura: `if False: return h` (morto por sn1p, pela leitura) e o farol sem `not s['host'] and` (morto por sn1p2, pela
  leitura). Cada texto casa uma linha só do SUT (`grep -cF` = 1, l.973 e l.1066).
- Da 1ª passada, rodados numa cópia: zz3 (unknown vira host) e zz4 (host só no 1º laço) mortos.

## Limites declarados

- Os achados 3 e 4 acima.
- A família `baton_pulse` inteira não chegou ao fim na VPS (teto do lease com a carga acima de 22); a execução dela e o
  recibo do pré-voo completo vêm do notebook (KG-36), no head e4defed4e.
