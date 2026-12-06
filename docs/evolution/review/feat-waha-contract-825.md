---
branch: feat/waha-contract-825
pr: pendente
date: 2026-12-06
reviewed_diff_sha256: bdb16e16ac4e4bd08b13f476f15f684adbd5a552de59727b6eb17504387f8ca5
reviewed_code_sha256: 0adce493c061b970a167e9beb6bdfaff951e2bf9ea2b59b5977f18e1b52b9cbc
reviewed_head: dd90e1281
findings_total: 6
findings_real: 6
findings_blocking: 3
tokens: 129343
duration_min: 3
findings_fixed: 5
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente novo branch-code-reviewer, só leitura, sem a conclusão da sessão no brief; 2 passadas"
nota: "1ª passada sobre 5260ef44d+e5ed270e6 (FINDINGS, 6 achados); curas em dd90e1281; 2ª passada sobre dd90e1281 (APPROVED)"
---

# Passada adversarial: `feat/waha-contract-825`

## O que muda

Declaração `waha.capabilities.tsv` do adapter WAHA: `rule.channel_loss_keeps_queue`, `rule.leak_guard` e
`rule.secret_never_out` passam a `implemented` (PRs #104, #105 e #110 da onion-messaging, conferidos MERGED);
`rule.rate_cap_pending` e `rule.retention` seguem `partial`. Resultado: 15 de 17 obrigatórias. O `waha.md` diz o que
falta. No grafo do contrato, dois selos do maestro de 2026-12-05 pelo `kg-decide-seal.sh`: retenção de 30 dias
(`D_WAHA_THIRD_PARTY_RETENTION_30D_1205`) e o `sessions/` cifrado no backup, a medir
(`D_WAHA_SESSIONS_BACKUP_ENCRYPTED_MEASURE_1205`).

## Achados

1. (média, bloqueante, curado) `rule.rate_cap_pending` marcado `implemented`, mas a resposta no fio (`watcher reply`)
   não tem ritmo nem teto, que o vocabulário pede. Voltou a `partial`, com a lacuna na nota.
2. (média, bloqueante, curado por declaração) `rule.leak_guard`: sem `IDENTITY_FILE` a guarda de audiência não age.
   A nota diz isso e data o fato ao #105.
3. (média, bloqueante, curado) cabeçalhos do tsv e do `waha.md` diziam «medido só por leitura em 2026-11-22» e a
   recepção «corpo bruto»; agora separam a 1ª medida das linhas por PR e dizem os 5 campos desde o #59.
4. (baixa, curado) `rule.secret_never_out` tirou o `remind.py` da fonte e omitia que o notify-partner lê a chave sem a
   máscara do #110; fonte e nota corrigidas.
5. (baixa, curado) o item da chave no credstore (`LoadCredential`) sumiu do `waha.md`; agora diz que não foi medido
   e aponta o README.
6. (baixa, não curado) a medida nova (15/17) não tem nó de evidência próprio no grafo; ver Limites.

## Mutantes

Não se aplica: o diff é dado (tsv), prosa e dois nós gravados pelo selador, que roda o próprio gate (radar
`--integrity --schema` exit 0, contrato rc 0, nomes sem achado). O juiz `conformance.py --strict` foi rodado nas duas
cabeças (16/17 antes da cura, 15/17 depois).

## Limites declarados

- Achado 6: `E_CHAT_WAHA_CAPABILITIES_MEASURED_1122` segue com 3/17 como evidência datada; a contagem nova vive no
  tsv (SSOT da declaração) e no `waha.md`. Um nó `E_…_1206` que a supere fica para quando a retenção fechar.
- O card pedia `rule.rate_cap_pending` em `implemented` (15→16/17); o refutador mediu que só o envio cobre a regra.
  Fica `partial` até a resposta no fio ter ritmo e teto (lado da peça).
- O assunto do commit 5260ef44d diz «16 de 17»; é histórico. O PR diz 15 de 17.
