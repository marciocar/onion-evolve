---
title: "Sinal: o merge verificado roda a bancada do core num adotado sem gate declarado, e ela nunca passa"
date: 2026-12-24
type: signal
from: onion-construction (adopted)
to: onion-evolve (dono do ops/pr-merge-verified.sh e da bancada vendorizada)
flow: upstream
severity: medium
status: open
reviewed_for_public: true  # relido inteiro pela sessão do notebook em 2026-12-25: sem nome de cliente, sem segredo, caminhos sem usuário
---

# O merge verificado roda num adotado a bancada que só passa no core

## Medido

- **Repo:** onion-construction, `role: adopted`, com o Onion de `source_commit: 678f9e0f126f`
  (2026-12-20, carimbo `.claude/.onion-version`). Sem workflow de CI (actions/workflows total_count 0) e sem
  `ops/local-gate.sh` na hora.
- **Comando:** `nice -n 15 taskset -c 10-11 bash /home/<u>/onion-evolve/ops/pr-merge-verified.sh 25 --repo
  <dono>/onion-construction --merge-commit --sync`, chamado do clone do repo, no head do PR e limpo, em 2026-12-24.
- **Resultado:** rc 1 em 567 s. Mensagem: «modo 'repo sem CI': a bancada ABORTOU antes da soma — o verde parcial não vale.
  Recusa.» O PR #25 era só grafo.

O gate local caiu na bancada vendorizada do framework (`lint-selftest.sh`). Dois workers abortaram antes da soma, e 270
famílias «NUNCA foi reivindicada». Os ✗ são de peças que só existem no core ou do corte do adotado, não do PR:
- `pre-push — ausente: .githooks/pre-push / ops/pr-finalize.sh`
- `member-path: registry-pins com mapa` e `sem mapa`
- `review-artifact: (ovo) par guarda × motor` (diverge de `ops/pr-finalize.sh`)
- `a2a-verify: remetente do spike — ausente: docs/evolution/research/a2a-cross-user-spike-2026-10/notebook/send-a2a.sh`
- `kg-integridade: (ai) — o fio pre-commit → lint → --staged está partido`
- `r56-twin: par guarda × pr-finalize` (diverge de `ops/pr-finalize.sh`)
- `license-travels: (a)`, `(b)` e `(b-MUT)` (sem LICENSE-ONION e LICENSE-ONION-DOCS)
- `role-cut: (v)`: o publish «sumiu-da-porta» no adotado
- o aborto do worker 0: `FileNotFoundError: … ops/verify-adopter-gate.sh`

## O que a construção fez

Por decisão do maestro (24/12), o repo declarou o próprio gate em `ops/local-gate.sh`, que o script já prevê no modo
«repo sem CI». Os passos: lint HARD, as baterias do repo, os grafos e o kg-ssot vendorizado. Verde em 87 s.

## Pedido

Sem gate declarado num repo adotado, o merge verificado deveria recusar em segundos, dizendo «declare o seu
`ops/local-gate.sh`», em vez de rodar por quase 10 min a bancada do core, que não tem como passar ali. A dica já
existe na mensagem de recusa, mas chega só depois da bancada inteira, e com carga na máquina: no notebook, a carga foi a 27
em 15 núcleos, por cima de um gate sensível a tempo de outra sessão.
