---
branch: fix/kg-39-bench-idle-waits
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: 8befea4d8317f714b2aa64ce8827787a5daf85ba9a4d498d0e46e1c15e4dea8f
reviewed_code_sha256: ac389f8dfe90b21d9eb8c2bfe78c89c185f1ba56b79db7251c309b23ab8cb1c0
reviewed_head: 72ea4ab6d
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Passada isolada aberta pelo core (sessão dona) sobre o head 72ea4ab6d, só leitura, com mandato de refutar: APPROVED, 4 achados, todos limite, nenhum bloqueante."
nota: "tokens e duration_min 0 = não medido nesta sessão (a passada é do core)."
---

# Passada adversarial: `fix/kg-39-bench-idle-waits`


## O que muda

Troca esperas fixas sem medida da bancada por espera por evento ou porta que recusa na hora (KG-39, parte do SAC-1296):

- `serve_forever(poll_interval=0.01)` nos servidores falsos de `task-manager-{clickup,linear-archive,velocity}-bench.py` e nos
  dois de `ops/stt/selftest.py`: o `shutdown()` só volta no giro seguinte do select, e o padrão de 0,5 s parava cada caso.
- `task-manager-quota-fallback-bench.py`: os dois casos «sem rede» usam uma porta presa por `bind()` sem `listen()`, que recusa na
  hora, no lugar da porta 1 (no WSL2 em rede espelhada a porta 1 cala e cada pedido esperava os 30 s do `REQUEST_TIMEOUT`).

Nenhuma asserção muda. O teto segue (timeout do subprocess 60/120 s, `REQUEST_TIMEOUT` do adapter) e os casos «sem rede» seguem
exigindo rc 1 sem cair no local.

Medido na VPS em 17/12, pela fila em P2, uma vez cada, só a execução (sem a espera da fila), base origin/main 96d3a7ecc:

| Família | Antes (s) | Depois (s) | Casos · mutantes (iguais antes e depois) |
|---|---|---|---|
| task_manager_clickup | 50 | 12 | 27/27 · 22/22 |
| task_manager_linear_archive | 68 | 32 | 27/27 · 27/27 |
| task_manager_quota_fallback | 437 | 417 | 21/21 · 39/39 |
| task_manager_velocity | 406 | 202 | 127/127 · 191/191 |
| stt_service | 546 | 331 | 145 ✓ · 0 ✗ |

## Achados

Quatro, todos LIMITE (nenhum bloqueia); vão em «Limites declarados» como L1 a L4.

## Mutantes

## Limites declarados

- **L1.** Nada trava a regressão de tempo: só os timeouts (60/120 s do subprocess, `REQUEST_TIMEOUT` do adapter) seguram uma
  espera que volte; a bancada não mede a própria duração. Na mesma linha, o SAC-1428: o pré-voo (`preflight-families.sh`)
  escolhe família pelo corpo alterado no `lint-selftest.sh` e não escolhe a família de uma bancada `.py` externa (aqui o
  pré-voo P1 rodou só a shell_pipefail_robustness; as 5 famílias rodaram à mão, pela fila).
- **L2.** O ganho da cota só existe no WSL2 (a porta 1 cala lá; na VPS recusa, 437 → 417 s) e não foi medido pelo revisor.
- **L3.** A porta 1 segue nos caminhos `fake=None` da clickup e da linear-archive (verbos que não chegam à rede).
- **L4.** O servidor do `World` da cota fica no poll padrão: ele não tem `shutdown()`, então o giro de 0,5 s não pesa ali.
- Uma medição por condição, com a carga da VPS entre 8 e 16: os números são ordem de grandeza, não média.
