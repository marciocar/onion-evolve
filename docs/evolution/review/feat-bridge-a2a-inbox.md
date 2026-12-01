---
branch: feat/bridge-a2a-inbox
pr: 1802
date: 2026-11-30
reviewed_diff_sha256: 05ef7687918cf95a70dc782272337bc3c730a0b5cfe10b8b7da61b35b7efa055
reviewed_code_sha256: b9b368f2b8376559f1e16470632f5aae4afcb488e3519c87681e1579f4fc3e28
findings_total: 13
findings_real: 13
findings_blocking: 9
tokens: 363760
duration_min: 17
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (general-purpose, opus), duas passadas sem fork, com mandato de REFUTAR
nota: "1ª passada REPROVOU (6 achados, todos curados); 2ª passada APROVOU com ressalvas (1 médio e 6 baixos; curados o médio, 3 baixos e a parte rc 2 de outro, o resto declarado). tokens = soma das duas passadas (169074 + 194686); duration_min = 6 + 10 min arredondados. Campo elenxo_isolado acrescentado em 30/11 12:30Z pelo core: as duas passadas já foram de refutador isolado sem fork (campo reviewer); faltava só a declaração que o merge verificado lê. Rebase de 01/12 (~01:35Z) sobre a main: o conflito em lint-selftest.sh (SELFTEST_CORE_ONLY_FAMILIES) foi resolvido pela união das listas; uma passada de refutador isolado (sonnet, só leitura) conferiu que a única mudança de código é essa linha, que o PR acrescenta só bridge_a2a_inbox, sem remover nem duplicar token da main, e que os outros 6 arquivos têm as mesmas linhas +/−: APROVA."
---

# Passada adversarial: `feat/bridge-a2a-inbox`

## O que muda

- `ops/bridge-a2a-inbox.sh` (novo, core-only) instala na unit `onion-vps-bridge` o drop-in `50-a2a-member-inbox.conf`, exigido pelo onion-bridge#114, no molde do `ops/bridge-hardening.sh`. O drop-in leva as 4 variáveis `A2A_*` e `ReadWritePaths=-/srv/onion-dev-brain/inbound`.
- Verbos: `install [--apply]`, `verify`, `show` e `undo [--apply]`. Saída 0/1/2/3. O modo de teste só existe com `ONION_BRIDGE_A2A_INBOX_TEST=1`.
- Contrato da revisão do onion-vps-ops#63:
  - o `--apply` só escreve e roda o daemon-reload; o restart é do `ops/update-bridge.sh --restart`;
  - o `--apply` de produção recusa o wrapper que diverge do origin/main;
  - o `undo --apply` sem nada instalado sai rc 0;
  - o `verify` lê o environ e as credenciais do MainPID.
- A ponte grava na pasta do REMETENTE (`inbound/<signal.from>/`). O wrapper não cria pasta nenhuma.
- As caixas de leitura do tasks/get exigem só travessia (x). A cura mínima da vps-ops (2710 e 0710) passa.
- O ensaio e o verify rodam o MESMO leitor de revogação que a ponte chama.
- No lint-selftest:
  - família `run_bridge_a2a_inbox_selftests`, com 62 casos e 62 mutantes;
  - casos `(i1)` a `(i4)` do moat-gate;
  - a tupla `_MOAT_WRAPPER_COPIES` ajustada nos casos b5, m6 e s6.
- Veto do MOAT:
  - `ops/moat-targets.tsv` ganhou a linha `deploy` do drop-in e a linha `ato` `--apply`;
  - `.claude/hooks/lib/moat-judge.py` e `.claude/hooks/pretooluse-moat-gate.sh` fecham o modo de teste e a cópia não versionada.
- Grafo `a2a-backbone-product-2026-11`: +2 nós (a decisão e o achado do 502 do tasks/get), teto 72.

## Achados

**1ª passada: REPROVA, 6 achados, todos curados.**
1. (alta) O `tasks/get` do #114 dá 502 com `done/` e `rejected/` da conta da brain em 0750, e o verify dizia OK. Curado: o ensaio e o verify exigem x nas caixas de leitura e nas pastas do membro nelas. A cura do layout está na vps-ops (#63 e #64).
2. (média-alta) A checagem da lista de revogação não era a régua do leitor: modo da pasta, modo do arquivo, dono e forma ficavam de fora. Curado: roda o `a2a-revocation.py check` real, com o ambiente da ponte.
3. (média) O undo restaurava o errado depois de installs repetidos, e o backup podia ser sobrescrito no mesmo segundo. Curado: só o 1º install não desfeito grava o registro, e o backup ganhou nome com nanossegundos.
4. (média) Os grupos vinham do `/etc/group` (`--init-groups`). Curado: as credenciais saem de `/proc/<pid>/status` e são passadas ao `setpriv`; o gid da troca é conferido no processo.
5. (baixa) O modo de teste não era hermético. Curado: a unit tem nome de bancada e a trava de produção é recusada.
6. (baixa) Havia `-w` sem `-x`, faltava a sonda do sudo, e zero pastas de membro passava calado. Curado: exige `-w` e `-x`, sonda o `sudo -n` antes do pré-voo (rc 2) e a saída do verify diz quando a escrita não foi medida.

**2ª passada: APROVA com ressalvas.**
7. (média) O glob das pastas de membro roda como a conta do serviço: com `inbound/` só atravessável, ele zera a medida em silêncio. Curado: a contagem do root vai ao sh, e uma divergência reprova.
8. (baixa) O `undo` em ensaio apagava o registro órfão. Curado: o `rm` só roda com `--apply`.
9. (baixa) Faltava caso para `outbound/`. Curado com o caso (a62).
10. (baixa) Documentação contradizia o contrato: o comentário do `moat-targets.tsv` dizia «reinicia», e a narrativa do nó E_ dizia «lê». Curado.
11. (baixa) `refs/remotes/origin/main` ausente depois do fetch dava «DIVERGE» (rc 1). Curado: sai rc 2 «não medi».
12. (baixa) O leitor de revogação é suposto em `/home/onion/onion-evolve`, não medido no `.env` da ponte. Declarado.
13. (baixa) Itens declarados:
    - `verify` e `show` saem rc 3 com o wrapper sujo ou fora de checkout (o contrato do verify é 0/1/2);
    - o verify não confere o r dos `outbound/<m>/*.json` já existentes;
    - faltam casos para o fetch que falha, o grupo inexistente no verify e o MainPID ausente.

`findings_blocking: 9` conta os 6 da 1ª passada e os achados 7, 8 e 9, que o refutador pediu antes do merge. `findings_fixed: 10` conta os 6 da 1ª passada mais os achados 7, 8, 9 e 10. O achado 11 é a metade curada do item 6 da 2ª passada, e a outra metade está declarada no 13.

## Mutantes

- `run_bridge_a2a_inbox_selftests`: **124/124** (62 casos intactos, 62 mutantes mortos), com `LC_ALL=C` e `ONION_LOAD_PRIORITY=P1`, na worktree, em 2026-11-30. Cada caso troca a linha que carrega o comportamento e prova que o caso reprova.
- Alguns deles:
  - (a17): a pasta do REMETENTE contra o mutante que olha a pasta com o nome do receptor;
  - (a49): a cura mínima só com x contra o mutante que exige r;
  - (a31): o portão do origin/main, com um repositório git de bancada;
  - (a60): o glob cego da conta do serviço.
- moat-gate: verde com os casos (i1) a (i4) (tee no drop-in vetado, ensaio do wrapper versionado passa, modo de teste fecha, cópia fecha) e com b5, m6 e s6 ajustados.
- Nada rodou contra a unit viva, e nada passou por sudo de verdade.

## Limites declarados

- O leitor de revogação é suposto no clone servido `/home/onion/onion-evolve`, que é o `CLONE=` do update-bridge. Se o `.env` da ponte apontar o `ONION_CWD` para outro clone, o verify aprova o leitor errado.
- `verify` e `show` saem rc 3 com o wrapper sujo ou fora de checkout. Para a vps-ops o efeito é seguro: o rc 3 conta como reprovação.
- O verify não confere a leitura (r) dos `outbound/<m>/*.json` já gravados pela brain. Um arquivo em 0600 daria 502 `volta-ilegivel`.
- Não há caso para o `git fetch` que falha, o grupo da troca inexistente no verify, o MainPID ausente e a recusa de root (o wrapper recusa sempre, e a bancada não roda como root).
- A cópia de root delegada (`@rootcopy`) não existe para este wrapper. Ele recusa root, e o maestro o roda como operador pelo `!`.
- Sem restart, o /health antes do `--apply` saiu do wrapper. O restart e a prova de boot (`auth: enforce`) são do `ops/update-bridge.sh --restart`.
- O hook do MOAT barrou uma 3ª execução do refutador no modo de teste: uma função que desloca os argumentos cita um alvo do MOAT. É uma limitação geral do hook, anterior a este diff.

## Re-revisão (depois do 1º carimbo, 2026-11-30)

Depois do primeiro `pr-finalize --push`, o CI da #1802 acusou a família `kg_machine_path`: a isenção `x_path_is_content: "citação"` do nó `D_DEV_BRAIN_BRIDGE_INBOX_DROPIN_1130` não estava no baseline da REGRA 99 (Caminho de máquina em nó de .kg.yaml). A cura foi uma linha em `.claude/validation/kg-machine-path-baseline.txt`, emitida pela máquina (`kg-machine-path-check.sh --emit-baseline`), sem tocar em lógica. Revisei eu mesmo, sem refutador novo: o caminho É o conteúdo do nó, porque são os valores decididos do drop-in. O outro vermelho do mesmo CI, `pr-merge-verified (ot23)` (o «pode rodar» do meio do turno), é de uma família que este diff não toca, e a mesma bancada passou na main (a3614162, 04:25Z). Ficou declarado como intermitente, a reconferir no CI desta rodada.

## Recarimbo do selo na fórmula nova (2026-12-01, core)

O selo `f9beb170…` foi gravado com a fórmula ANTIGA (`onion_codehash_legacy`, patch-id com contexto). O #1812 a aceita no recarimbo, mas não a converte para a fórmula nova. Por isso o rebase sobre o #1814 mudou o contexto, e o selo quebrou sem que o código tivesse mudado. A prova:

- **Fórmula nova** (`onion_codehash`, só linhas ±) sobre o head enviado `05ee8a7df` (base `da68a1591`): `b9b368f2b8376559f1e16470632f5aae4afcb488e3519c87681e1579f4fc3e28`.
- **Fórmula nova** sobre o head rebaseado (base `eea11225d`): `b9b368f2…`, igual. As 974 linhas de código conferidas são idênticas.

O selo passa a ser o da fórmula nova. Não houve re-revisão porque não houve código novo.
