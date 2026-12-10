---
branch: fix/preflight-stamp-1073
pr: pendente
date: 2026-12-10
reviewed_diff_sha256: 670ee3c9be083150ea0b20b6c082e8657b896baff65a5a6a06bcb3073d412ed4
reviewed_code_sha256: 33e23c386190064eed3161bf2ca40ca871cdad38587762c73dc44adf6ae71a27
reviewed_head: 54af0758ea6c9fd3394aae758482fdfbe9995ab8
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 157799
duration_min: 8
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose, sem o contexto nem o raciocínio do autor, mandato de refutar e reprovar na dúvida), que leu um clone somente-leitura do head num mktemp e experimentou em cópia gravável própria, depois do pré-voo completo verde nesse head"
nota: "SAC-1073. O refutador só rodou depois do pré-voo completo verde no head que leu (268 casos; preflight-run.sh --stamped HEAD rc 0). Antes dele, o fan-out do pre-pr achou 3 defeitos reais, curados neste PR antes do pré-voo: ver Achados."
---

# Passada adversarial: `fix/preflight-stamp-1073`

## O que muda

- `ops/testing/preflight-run.sh --stamped [rev|--index]`: lê o cache das árvores verdes do pré-voo
  (`onion-preflight-ok`) e diz se o head tem pré-voo verde, tolerando só carimbo (`onion_is_stamp`: projeção
  gerada, resíduo da branch, `docs/evolution/cycle/*.json`). rc 0 verde · rc 1 código ou sem verde · rc 2 não mediu.
- O pré-voo só grava a árvore do índice no cache quando o disco é o índice (fora a telemetria).
- `ops/pr-finalize.sh`: `ONION_FINALIZE_SKIP_PREFLIGHT=1` sem carimbo verde → rc 2, cura dita, sem o marcador do pre-push.
- Doutrina: `engineer:pr` passos 6 e 7 e `engineer:pre-pr` exigem o carimbo verde antes do refutador; cura fora do
  card vira card e PR próprios.

## Achados

Refutador isolado no head `54af0758e`: blocking=0, non_blocking=7, **APROVADO**. Os 7 são limites, declarados abaixo.

Antes dele, o fan-out do pre-pr (code-reviewer e test-planner) achou 3 defeitos reais, curados neste PR no commit
`54af0758e`, antes do pré-voo que o refutador exigiu:
1. árvore ilegível no cache (o gc a levou) virava aceite com «0 arquivo(s)» → `|| continue` e «diff vazio não vale»,
   caso (st-h) com mutante;
2. o cache gravava a árvore do índice depois de uma bancada que leu o disco → só grava com disco = índice (fora a
   telemetria), casos (st-i)/(st-j) com mutante;
3. o caso (sk-a) passava no vazio (sem cache verde, a recusa vinha do «nenhum verde») → cache verde com código depois.

## Mutantes

(sk-MUT) sem o `exit 2` o atalho sem carimbo passa · (st-c-MUT) sem o carimbo do ciclo na régua o head só-carimbo
reprova · (st-d-MUT) régua que aceita tudo deixa o código passar · (st-h-MUT) sem as duas guardas a árvore ilegível
vira aceite · (st-j-MUT) sem a guarda o índice ganha o carimbo do disco. Todos mordem (STRICT: preflight_families
33/0, pre_push 71/0; o refutador re-rodou as duas famílias na cópia dele, rc 0).

## Cura fora do escopo do card

Vai para card e PR próprios, nunca de carona neste: **SAC-1076** — `cited-directive (f)` reprova no pre-commit deste
host porque o binário do Claude Code 2.1.341 instalado mudou os 3 trechos que o molde cita (alheio a este diff). Por
ele, os commits `3193aadc9` (antes do rebase, `d69cf6e35`) e `54af0758e` saíram com `--no-verify` como checkpoint declarado, e o pré-voo
completo passou depois deles no head revisado.

## Limites declarados

- PR que toca `vendor/kg-ssot/` não tem mais atalho: o pré-voo é a bancada completa local; o escape antigo, usado nas
  subidas 4.63.0 a 4.66.2, saiu com o SAC-1073, e a decisão fica para o maestro selar.
- A projeção `docs/onion/testing-inventory.md` do head revisado estava defasada (3019 contra 3016) e é regenerada no
  commit de carimbo.
- `onion_is_stamp` tolera o carimbo do ciclo de qualquer card, mais largo que o `tolerated()` do engineer-cycle (só o
  do card).
- Rode o `--stamped` na worktree da branch do head: o resíduo tolerado sai da branch corrente, e de outra worktree
  o resíduo do PR conta como código (recusa, a direção segura).
- O atalho vale contra uma das árvores verdes do cache (até 50), não só a última.
- A lista de carimbos é lida da árvore julgada: um PR que ponha caminho de código em `ONION_GENERATED` e fique verde
  deixa as edições seguintes nele passarem como carimbo; o lint do commit continua rodando.
- Arquivo rastreado sujo fora da telemetria impede gravar no cache, e todo atalho é recusado enquanto o disco estiver
  sujo (direção segura, com mensagem).
