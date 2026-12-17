---
branch: fix/kg-39-bench-idle-waits
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: "passada isolada PENDENTE: os campos do revisor seguem PREENCHA até o core rodar o refutador"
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

## Mutantes

## Limites declarados

- Uma medição por condição, com a carga da VPS variando entre 8 e 16: os números são ordem de grandeza, não média.
- Na VPS a porta 1 já recusa, então o ganho da cota (437 → 417 s) é quase todo do WSL2; o resto é trabalho real (39 mutantes).
- Ficam com a porta 1 os caminhos sem servidor da clickup e da linear-archive (`fake=None`): verbos que não chegam à rede.
- O pré-voo (`preflight-families.sh`) escolhe família pelo corpo alterado no `lint-selftest.sh`: mudar só a bancada `.py`
  externa não põe a família dela no pré-voo. As 5 famílias foram rodadas à mão, pela fila.
