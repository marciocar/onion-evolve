---
branch: feat/kg-93-rerank-service
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: 79175bfa96c3d33c6d30787808b2c5a0e21ea947eef8aac41f4bb8bda95b5eef
reviewed_code_sha256: e343a279c5261459b84fd8f3a20cd83088383c0c643b8c14f2e5e329cd44b375
reviewed_head: 209f92344
findings_total: 5
findings_real: 5
findings_blocking: 2
tokens: 294296
duration_min: 11
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutadores isolados (3 rodadas, cada um novo, só leitura em cópia mktemp, default REPROVADO)
nota: "Rodada 1 (agente anterior): REPROVADO, 1 bloqueio (o pedido vencido por deadline gravava 3000 ms e nunca cruzava p95 > 3000), curado para 3001. Rodada 2, só o delta: REPROVADO, 1 bloqueio (o smoke não isolava o cross-encoder), curado em 92e351304. Rodada 3, só o delta: APROVADO, 0 bloqueios, 2 limites. tokens e duration_min somam as rodadas 2 e 3; os números da rodada 1 não ficaram registrados (contada aqui só pelo bloqueio que achou)."
---

# Passada adversarial: `feat/kg-93-rerank-service`

## O que muda

O serviço residente de reordenação do kg_ask (onion-vps-rerank, PR 2 do desenho rerank-design-1217):
`ops/rerank/server.py` (protocolo v1 num socket Unix, um trabalhador e fila 2, partida fail-closed pelos
sha256 do cross-encoder, do tokenizer e do embedder), `selftest.py` sem modelo, `smoke.py` com o modelo
real, `requirements.lock` com hashes, `ops/rerank-service.sh` (show/install/verify/revert, ensaio por
padrão), o `--apply` em `ops/moat-targets.tsv`, o alarme `p95-alarm.py` e a fonte `rerank-p95`.

## Achados

1. (blocking, rodada 1, curado) O pedido descartado por `deadline` gravava `total_ms` = 3000 exatos e
   nunca cruzava o limiar `p95 > 3000`. Cura: `DEADLINE_LOG_MS = 3001`; a rodada 2 conferiu (90 linhas de
   900 ms + 10 de 3001 dão p95 3001 e o alarme dispara) e o mutante `3000` reprova na bancada.
2. (blocking, rodada 2, curado) A checagem «o nó relevante sobe para 1º» do smoke passava com um CE de
   nota constante, porque o RRF sozinho já punha o `D_RERANK` em 1º (medido com o embedder fixado). Cura:
   a checagem «o CE reordena» exige que a resposta difira da ordem do RRF dos mesmos itens, com notas
   distintas. A rodada 3 provou por simulação com o próprio `Server.rank` (6000 avaliações, 0 falsas
   aprovações) e o smoke real saiu n_fail=0.
3. (non-blocking, rodada 2) `3001` duplicado em `selftest.py` (`DEADLINE_ROW`) e `server.py`.
4. (non-blocking, rodada 3) Nenhuma checagem afirma `rrf_order[0] != "D_RERANK"`.
5. (non-blocking, rodada 3) A morte do trabalhador (rc 70) e `ready=false` não têm caso na bancada.

## Mutantes

Família `rerank_service`: 20 mutantes, 21 passaram e 0 falharam; pré-voo das famílias tocadas verde (190).
A cura do achado 2 é checagem do smoke, fora da bancada: provada pela simulação da rodada 3. A saída rc 70
do trabalhador foi provada à mão (exceção injetada em `_work`).

## Limites declarados

- O caso do alarme, rodado isolado, usa 3001 fixo; o acoplamento com o servidor só vale quando o grupo `queue` roda antes.
- O smoke barra o CE constante e o CE que devolve a ordem do RRF, mas não um CE que ignora a pergunta e mesmo assim reordena, já que o RRF põe o `D_RERANK` em 1º com este embedder.
- A morte do trabalhador (rc 70) e `ready=false` foram provados à mão, não pela bancada.
- A revisão do pre-pr deixou no KG-103: casos do índice e da recarga, percentil do p95, install do wrapper em `--test`, o `rerank-p95` que acusa homem-morto no pulso do merge até o deploy, o cron do alarme e o grupo de leitura do log (ato do maestro). O índice de vetores é o KG-99; a cópia do wrapper no juiz do MOAT, o KG-100.

## Rodada 4 (só o delta do rebase, 2026-12-18)

O rebase sobre a main (que recebeu o PR #1937, KG-78) deu conflito na linha `SELFTEST_CORE_ONLY_FAMILIES` de
`.claude/validation/lint-selftest.sh`. A resolução manteve as duas famílias novas (`gokapi_upload` e `rerank_service`).
Refutador isolado novo (sonnet, só leitura) conferiu o delta entre `92e351304` e `209f92344`: o código fora de docs vem
inteiro da main (o `ops/gokapi-upload.sh` é idêntico à main, e as linhas do `lint-selftest.sh` contra a main são as que o
KG-93 já trazia); a lista tem 46 famílias, sem perder nenhuma da main nem do PR; `bash -n` rc 0. Veredito APPROVED, sem
achados. Custo: ~84 mil tokens de subagente e 2 min.
