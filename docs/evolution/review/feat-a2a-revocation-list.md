---
branch: feat/a2a-revocation-list
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 261d79d760d862749a2f1fbf0a0c2d5187700ea337ed800ce04cabf6664fde7c
reviewed_code_sha256: 35bb9198ce14d2b0f6a9b5c6dc1e45831033b4d789adbbf4d7a3b2f5ffc6f76a
findings_total: 6
findings_real: 6
findings_blocking: 0
findings_fixed: 6
tokens: 135395
duration_min: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Refutador separado (general-purpose, opus), sem o contexto da conversa, só leitura, mandato de refutar; recebeu os caminhos e o requisito, não a conclusão."
nota: "PR de catraca (camada 5c do a2a-verify.sh). A ponte (onion-bridge #114) teve refutador próprio, com 4 achados curados lá."
---

# Passada adversarial: `feat/a2a-revocation-list`

## O que muda

Este PR cria a lista de revogação da federação A2A, que é o item 1 do MVP do canal dev↔brain. A lista é de negação,
no modelo da CRL, e tem um leitor e um escritor de referência (`a2a-revocation.py`). O gate ganha a camada 5c
(`a2a-verify.sh`). O contrato fica em `docs/evolution/federation/a2a-revocation-list.md`, e a decisão no nó
`D_DEV_BRAIN_REVOCATION_LIST_FORMAT_1129`.

## O que o refutador achou (6, todos reais, todos curados)

1. **Média. «Em todo receptor» era falso.** O gate só confere a lista onde o receptor a exige ou onde a env está
   no ambiente, e a ativação ligava a exigência só na brain. **Cura:** o contrato diz «em todo receptor que confere a
   lista». A ativação liga a exigência em `brain-granaai` e em `onion-evolve` e põe a env na ponte e no daemon da
   fila.
2. **Média/baixa. Arquivo do root num diretório do core era recusado.** Um `sudo revoke` fechava todo o tráfego e
   travava o próprio escritor. **Cura:** o arquivo vale se for do dono do diretório ou do root. Saiu a checagem
   `dir-owner-foreign`.
3. **Média/baixa. A trava `flock` não tinha teste.** Sem ela, 11 de 20 revogações concorrentes se perdiam, e mesmo
   assim a bancada passava. **Cura:** caso novo na bancada (20 `revoke` em paralelo: 20 membros, sequência 21) e
   mutantes `sem-trava` e `grava-no-lugar`, ambos mortos.
4. **Baixa. A readmissão descrita no contrato não funcionava.** A entrada do membro revoga também o kid novo.
   **Cura:** o contrato diz isso e deixa a readmissão fora do MVP.
5. **Baixa. Kid que começa com `-` virava opção do argparse.** **Cura:** o gate passa `--member=` e `--kid=`. Caso
   novo na bancada.
6. **Baixa. O pino de dono era opcional.** **Cura:** a ativação põe `A2A_REVOCATIONS_OWNER_UID` na ponte e no
   repassador.

## Prova depois das curas

- `a2a-revocation-bench.py`: 67/67.
- `a2a-revocation-mutants.sh`: 27/27 mortos.
- `run_a2a_revocation_selftests`: 16/16, com 3 mutantes da camada do gate.
- A família `a2a_verify` segue verde.
- Simulação de ponta a ponta com a ponte em porta local: 9 passos verdes, incluindo o gate sozinho vetando
  `revoked:member`.
