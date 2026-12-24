---
title: "Teste em máquina compartilhada pede workers ao helper (a esteira de dez/2026)"
category: concepts
tags: [teste, carga, load-lease, workers, jest, nx, pytest, esteira, maquina-compartilhada]
status: candidato
date: 2026-12-12
verified_at: 2026-12-12
---

# Teste em máquina compartilhada pede workers ao helper

> Nasce do SAC-1139 (épico SAC-1127, «PR em menos de 1h»). O porquê e a medição ficam no nó
> `C_PECA_WORKERS_DE_TESTE_PELO_LEASE_2026_12_12` do grafo
> `docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml` (no core).

## 1. A esteira de dez/2026

Ordem do maestro em 11/12/2026: seguir o padrão de esteira de dez/2026, ajustado à necessidade. As fontes são
de fornecedor (Anthropic, Graphite, Samsara, Linear), registradas no comentário do card SAC-1139:

| Onde | O que roda |
|---|---|
| **Local** | só o **afetado** contra o merge-base, com **workers limitados** |
| **PR** | o afetado com cache e o e2e inteiro |
| **main e noturna** | a bancada completa |
| **fatia** | só se a espera passar de ~10 min |
| **teste novo** | roda 10 vezes (SAC-1128) |
| **intermitência** | vai para quarentena por card, sem revert (SAC-1129) |

No core, «só o afetado» já existe: a bancada seleciona por família a partir do diff. Este documento cuida da
cláusula «com workers limitados».

## 2. A cláusula

**Teste em máquina compartilhada pede o número de workers ao helper da casa, nunca ao padrão do runner.**

O jest, o nx e o pytest-xdist abrem quase um worker por núcleo, sem olhar a carga. Na noite de 11/12/2026 a VPS de
8 núcleos chegou a carga 42. Nada se perdeu, mas quatro sessões rodavam teste pesado juntas, sem teto comum: jest
com cerca de 14 workers, nx, o bench de CI de um adotante de campo e a bancada do core. O load-lease do core só
disciplina a maquinaria do core. No adotante, mutantes caíram por falta de vaga (1800 s) e uma família bateu o
teto de 180 min, sem defeito no código. Foram dois ciclos de CI perdidos num repo só.

```bash
bash .claude/utils/orchestration/test-workers.sh                # o número, de onde veio, e as linhas prontas
npx jest --maxWorkers="$(bash .claude/utils/orchestration/test-workers.sh --n)"
eval "$(bash .claude/utils/orchestration/test-workers.sh --env)"  # ONION_TEST_WORKERS=N, NX_PARALLEL=1,
                                                                   # PYTEST_XDIST_WORKERS=N, PYTEST_XDIST_AUTO_NUM_WORKERS=N
pytest $(bash .claude/utils/orchestration/test-workers.sh --flags pytest)   # -n N
npx nx affected -t test $(bash .claude/utils/orchestration/test-workers.sh --flags nx)   # --parallel=1 -- --maxWorkers=N
```

**No nx, uma tarefa por vez.** O `--parallel` do nx conta **tarefas** simultâneas, e cada tarefa jest abre os
workers do próprio jest. Com `--parallel=N` sozinho, o total vira N tarefas vezes ~nproc workers, que é o
incidente de novo. Por isso a receita é `--parallel=1` e os N workers repassados ao runner (`-- --maxWorkers=N`),
e o `--env` exporta `NX_PARALLEL=1`. O `PYTEST_XDIST_AUTO_NUM_WORKERS` é lido pelo pytest-xdist no `-n auto`. O jest
não lê variável de ambiente para isso, então use `--maxWorkers`. No `--env`, a explicação vai para o stderr e o
stdout traz só a linha `export`.

## 3. A conta (uma régua só, a do lease)

O helper **sourça** o `ops/load-lease.sh` e usa a régua dele (`ops/load-lease.conf` e o ambiente): HIGH 15, (core-only)
RESUME 12, psi 30, SLOT_CPUS 2 e SLOTS_MAX 4, os números de hoje. Não há um segundo limiar.

| Estado medido | Workers |
|---|---|
| load ≥ HIGH, ou psi ≥ PSI_HIGH | 1, e o certo é esperar o lease antes (`bash ops/load-lease.sh wait`) (core-only) |
| RESUME ≤ load < HIGH (a borda) | 1 |
| load < RESUME (livre) | piso(RESUME − load), entre 1 e o menor de SLOTS_MAX × SLOT_CPUS e nproc |
| sem lease: script não achado, `ONION_LOAD_LEASE=off` ou plataforma sem fonte de carga | **2, o padrão conservador declarado** (uma vaga de passo pesado no default do lease), dito na saída. É fixo: sem lease não há régua para ler |
| runner **hospedado** do CI (`GITHUB_ACTIONS=true` e `RUNNER_ENVIRONMENT=github-hosted`) | nproc: a máquina é só daquele job |
| runner **auto-hospedado** (`self-hosted`, ou sem `RUNNER_ENVIRONMENT`) | a régua, como qualquer sessão: divide a máquina (medido em 12/12: três runners na VPS de 8 núcleos) |
| fonte de carga que existe e não se lê | rc 2, sem número (falha fechada, como o lease) |

**Onde o helper acha o lease:** primeiro em `ONION_LOAD_LEASE_SCRIPT`; depois em `ops/load-lease.sh` na raiz git (core-only)
do diretório atual; por fim na raiz git do próprio helper. O `ops/` é do core e não viaja para o adotante. Um
adotante **na mesma máquina** aponta `ONION_LOAD_LEASE_SCRIPT` para o lease do core e passa a dividir a régua
com ele. Sem isso, vale o padrão conservador.

## 4. O que o helper NÃO faz (limites declarados)

- **É recomendação, não teto duro.** Quem ignora o número não é barrado. O teto duro (cgroup ou `systemd-run
  --user` com `CPUQuota`, por sessão) é ato de infraestrutura do maestro e da vps-ops.
- **Não mede quem estourou.** O medidor de CPU por sessão-dona no baton-pulse é o SAC-1137.
- **Não segura vaga nem divide a folga.** O número vale no instante da medição e não desconta as vagas que outros
  já seguram. Quatro sessões que larguem juntas com carga baixa recebem, cada uma, a folga inteira, porque o load de
  1 min atrasa. Para entrar na fila de passo pesado, use `bash ops/load-lease.sh run -- <comando>` e peça os workers (core-only)
  dentro dele. Descontar as vagas presas é a próxima fatia.
- **Sob roubo de CPU (steal) o número é pessimista, e não se lê o st.** Medido em 12/12/2026, com st entre 67% e 70%
  numa VPS: o load ficou entre 20 e 40 e o psi entre 75 e 90 sem trabalho a mais, porque a máquina física dava menos
  CPU à VPS. A régua lia load e psi; o st não. Sob steal o helper dá 1. Desde 2026-12-24, com o load
  abaixo de 15 (HIGH) e o psi em 30 ou mais, o lease lê o st para o P1 que pede vaga: se ele passa de 40%, o P1 entra
  quando não há outra vaga pega, e os outros esperam (KG-vps-588). O `check` e o `wait` não têm essa exceção, e com load
  de 15 ou mais ninguém entra. Antes disso, o maestro liberou
  um piso temporário pelo ambiente (`ONION_LOAD_RESUME=20 ONION_LOAD_HIGH=25 ONION_LOAD_SLOTS_MAX=1
  ONION_LOAD_PSI_HIGH=95` enquanto o st passar de 50%, card SAC-1156), e o helper o segue porque lê a mesma régua.
  Este helper ainda não lê o st: isso fica com o SAC-1156 ou o SAC-1137.
- **O próprio lease** ainda passa direto em qualquer runner com `GITHUB_ACTIONS=true`, inclusive o auto-hospedado.
  O helper já distingue os dois; corrigir o lease é outra peça.

## Referências

- Helper: `.claude/utils/orchestration/test-workers.sh`; bancada: a família `test_workers` do `lint-selftest.sh`,
  que tem mutantes para a leitura da carga, o psi, o padrão sem lease (nos dois ramos), o CI auto-hospedado e a
  receita do nx; cada mutante tem de dar o número que prova a âncora, não só «outro número».
- Lease: `ops/load-lease.sh` e `ops/load-lease.conf` (core). A régua foi selada no nó (core-only)
  `D_SO_LIMITES_DERIVADOS_DO_LEASE_1106`.
- KB irmã: [agent-orchestration.md](agent-orchestration.md).
