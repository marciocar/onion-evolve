---
branch: feat/test-workers-from-lease
pr: pendente
date: 2026-12-12
reviewed_diff_sha256: 5e487e0f752480a5ca3e4dc926890a5c6f43b191ec6e61efc75734d7f98a4210
reviewed_code_sha256: 4391fe64524bc3605deb429f6557850047864a12b0d9cf81f37ebc6021525802
reviewed_head: a3fdf79b2
findings_total: 21
findings_real: 21
findings_blocking: 6
tokens: 602000
duration_min: 21
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: cinco passadas de subagentes general-purpose isolados, com mandato de refutar e default REPROVADO, só leitura, cada uma em mktemp -d próprio sobre cópias (diff + helper + lease), sem tocar no repo; a 2ª, a 3ª, a 4ª e a 5ª leram o delta desde a anterior
nota: "1ª passada REPROVOU (B1 CI auto-hospedado com nproc, B2 nx multiplicando). 2ª REPROVOU (B3 RUNNER_ENVIRONMENT herdado do runner, M1 mutante que quebrava em vez de mudar o número). 3ª APROVOU com N7/N8. A bancada real pelo lease abortou sob set -e (rc=$? no _tw_run), achado nosso e curado. 4ª REPROVOU (R4-1 envbad fora de condição). 5ª APROVOU b284cdd9e com R5-1 non-blocking. 6ª (sobre o delta c96135f5e, só comentário e prosa, provado por diff sem comentários) APROVOU com N1 e N2 non-blocking. 7ª (sobre a3fdf79b2: o label do nó do grafo encurtado de 460 para 133 caracteres, o detalhe movido literal para a narrative) APROVOU com N3 e N4 non-blocking; radar rc 0 e kg-gate-ci rc 0 numa cópia. A bancada rodou pelo lease com o piso temporário do maestro (SAC-1156: RESUME 20, HIGH 25, SLOTS_MAX 1, PSI_HIGH 95, st > 50%). tokens = soma das cinco passadas medida no retorno dos subagentes; duration_min = soma das durações medidas."
---

# Passada adversarial: `feat/test-workers-from-lease`

## O que muda

O helper `.claude/utils/orchestration/test-workers.sh` diz quantos workers o jest, o nx e o pytest podem abrir numa
máquina compartilhada. Ele sourça o `ops/load-lease.sh` e usa a régua do lease, sem limiar novo:
- 1 worker com carga alta, psi alto ou na borda;
- piso(RESUME − load), com o teto do lease e de nproc, quando a máquina está livre;
- 2, declarado, sem lease;
- nproc só no runner hospedado do CI.

No nx, a receita é uma tarefa por vez, com os workers repassados ao runner.

A KB `shared-machine-test-workers` registra a esteira de dez/2026 e a cláusula. O nó
`C_PECA_WORKERS_DE_TESTE_PELO_LEASE_2026_12_12` entra no grafo merge-accel. A família `test_workers` vai para a
bancada. Também corrigimos as contagens de KB (128 → 129) que o pre-commit apontou.

## Achados

| id | passada | classe | achado | desfecho |
|---|---|---|---|---|
| B1 | 1ª | blocking | runner auto-hospedado nesta VPS (três runners em 8 núcleos) recebia nproc em qualquer carga | curado: só `RUNNER_ENVIRONMENT=github-hosted` recebe nproc; caso (f) e mutante (f-MUT) |
| B2 | 1ª | blocking | `nx --parallel=N` multiplica pelos workers do jest; JEST_WORKERS ninguém lê | curado: `--parallel=1 -- --maxWorkers=N`, NX_PARALLEL=1, JEST_WORKERS removido; caso (h) e (h-MUT) |
| N1 | 1ª | non-blocking | ramo «sem fonte de carga» sem caso nem mutante | curado: (e2) e (e2-MUT) |
| N2 | 1ª | non-blocking | `--env` com texto do ambiente no stdout quebrava o eval | curado: explicação no stderr, TW_WHY numa linha; caso no (h) |
| N3 | 1ª | non-blocking | sourçar o helper ligava `set -u` em quem chama | curado: `set -u` só na execução direta |
| N4 | 1ª | non-blocking | não desconta vagas presas: sessões largando juntas recebem a folga inteira cada | limite declarado |
| N5 | 1ª | non-blocking | o 2 sem lease é fixo | limite declarado (KB diz que é fixo) |
| N6a | 1ª | non-blocking | nó e KB herdavam B1/B2 | curado junto |
| B3 | 2ª | blocking | caso (f3) herdava `RUNNER_ENVIRONMENT=github-hosted` e reprovaria no CI do core | curado: `env -u RUNNER_ENVIRONMENT` |
| M1 | 2ª | blocking | (e-MUT) quebrava (tw_nproc indefinida) e «passava»; mutantes só exigiam «diferente» | curado: âncora dentro do tw_compute e todo mutante exige o valor que prova a âncora |
| N6b | 2ª | non-blocking | TW_N vazio saía rc 0; frase mandava esperar o lease no CI auto-hospedado | curado: rc 2 em TW_N não inteiro ≥ 1; frase própria no auto-hospedado |
| N7 | 3ª | non-blocking | a frase do auto-hospedado não tinha teste | curado no (f) |
| N8 | 3ª | non-blocking | a guarda de TW_N vazio não tem caso próprio (pega por tabela no (c/d)) | limite declarado |
| S1 | bancada | blocking | sob o `set -euo pipefail` da bancada, `o="$(…)"; rc=$?` matava a suíte no caso rc 2 | curado: `&& rc=0 \|\| rc=$?`; runner extraído passou a usar set -euo pipefail |
| R4-1 | 4ª | blocking | `envbad` fora de condição matava a suíte com helper quebrado | curado: `\|\| true` (5ª mediu 0/13 e 12/1 sem aborto) |
| R5-1 | 5ª | non-blocking | helper AUSENTE mata a suíte no `cp` do preâmbulo | limite declarado (mesmo padrão de 17 `cp` de `${REPO_ROOT}/ops/` na bancada) |
| ST | 3ª/core | non-blocking | sob roubo de CPU (st 67-70%) load e psi sobem juntos e o st não é lido | limite declarado na KB e no helper; leitura do st fica com SAC-1156 ou SAC-1137 |

- 6ª passada (c96135f5e): o delta não muda comportamento (diff do script sem comentários vazio); lint da REGRA 36 e da REGRA 106 com 0 HARD; o helper sem lease dá 2 workers rc 0 e com lease 8 rc 0.
  - (non-blocking) N1: sobra «No messaging» no comentário da l.9 do script; id federado público, não vazamento.
  - (non-blocking) N2: o marcador «(core-only)» cai fora do token que qualifica no render da KB.

- 7ª passada (a3fdf79b2): o label encurtado não perde informação (o resto do label antigo está literal na narrative; os outros campos do nó iguais); radar rc 0; kg-gate-ci rc 0, nenhum código novo.
  - (non-blocking) N3: o verified_against do nó diz «duas passadas»; já são sete.
  - (non-blocking) N4: a narrative do nó ainda nomeia o bench do adotante de campo pelo id federado (público, não vazamento).

## Mutantes

Cada mutante tem de dar o valor que prova a âncora, com rc 0:
- **(a-MUT)** sem leitura da carga: 8 com load 20;
- **(c-MUT)** sem o psi: 8 com psi 45;
- **(e-MUT)** com `ONION_LOAD_LEASE=off`, o padrão vira nproc: 16;
- **(e2-MUT)** sem fonte de carga, o padrão vira nproc: 16;
- **(f-MUT)** todo CI recebe nproc: 6 no auto-hospedado com load 20;
- **(h-MUT)** nx com `--parallel=N`: `--parallel=2`.

A 3ª passada aplicou cada mutante no helper verdadeiro e viu o caso correspondente ficar vermelho.

## Limites declarados

- **N4:** o helper não desconta as vagas presas no lease. A próxima fatia é descontar vagas presas × SLOT_CPUS.
- **N5:** o padrão sem lease é um 2 fixo.
- **N8:** a guarda de TW_N vazio não tem caso próprio.
- **R5-1:** com o helper ausente, a suíte aborta no `cp` do preâmbulo.
- **ST:** o st não é lido.
- **Recomendação, não teto duro:** o helper sugere o número; o cgroup e o `systemd-run` com CPUQuota são ato do maestro e da vps-ops.
- **CPU por sessão:** o medidor fica com o SAC-1137.
- **O lease no CI:** ele ainda passa direto em todo runner com `GITHUB_ACTIONS=true`, inclusive o auto-hospedado. É outra peça.

- N1 e N2 da 6ª passada e N3 e N4 da 7ª: texto, sem efeito no comportamento; curados fora deste PR no card SAC-1171 (gatilho: o próximo PR, caminho trivial), para não reabrir a passada.

## Os `confirmed` do grafo editado (REGRA 87)

Este PR acrescenta o nó `C_PECA_WORKERS_DE_TESTE_PELO_LEASE_2026_12_12` ao `merge-accel-2026-11`. Conferido contra
os três `confirmed` de maior impacto, nenhum responde nem refuta a peça:
- `E_MERGE_QUEUE_SO_EM_ORGANIZACAO` trata da fila de merge do GitHub. Esta peça não mexe em fila de merge.
- `E_MEDICAO_ESPERAS_POS_REBASE_2026_11_30` mede esperas de CI depois de rebase. Esta peça trata da carga local,
  que é outra causa de espera. A medição desse nó não a contradiz.
- `E_TREM_SUSPENSO_RESIDUO_POR_BRANCH_2026_12_01` suspende o trem local por causa do resíduo por branch. Esta é uma
  peça isolada, num PR de um card só, com resíduo próprio.
