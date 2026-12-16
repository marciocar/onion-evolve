---
branch: feat/sac-1285-adopter-version
pr: 1917
date: 2026-12-15
reviewed_diff_sha256: 185af82026af1e348effe0be347211e17ab8fa6e8b0222d9eb30bb72e698575b
reviewed_code_sha256: 84b5621477e6fdd0701ac4d88a6572a3dff8093b4a3e25a3ade5e82a2547f517
reviewed_head: a457ede4326a19846e34cc69bcbe49e424c9a278
findings_total: 36
findings_real: 35
findings_blocking: 7
tokens: 523855
duration_min: 28
findings_fixed: 30
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois subagentes general-purpose só leitura: um na 1ª passada, outro na 2ª e nos quatro deltas"
nota: "elenxo_isolado: true porque os dois revisores são subagentes separados, que não escreveram o diff. tokens = último contador informado de cada revisor (172135 + 351720). Mutantes: 65 no head lido, 64 mortos e 1 sobrevivente explicado (relato da sessão coordenadora)."
---

# Passada adversarial: `feat/sac-1285-adopter-version`

## O que muda

O core deriva a versão legível do Onion em cada adotante (`onion-vX.Y.Z-N-g<sha12>`), o `/meta:adopt` a grava no carimbo, e `ops/adopter-versions.sh` lista adotante, versão, commits atrás e data.

## Achados

Seis passadas. As cinco primeiras reprovaram; a última aprovou o delta `ec50629a406e..93fc8841a0d2`.

1. **Head `e94d1e7c2`, REPROVADO** (9 achados, 3 bloqueantes, todos curados). O motivo do derivador não chegava ao relatório do alvo; o medidor saía rc 0 com carimbo ilegível; história furada ou core raso viravam lacuna.
2. **Head `63055ffcb526`, REPROVADO** (8, 1 bloqueante). Pasta fechada e carimbo que é diretório saíam como "sem checkout", rc 0. Curados também: versão herdada de outro pin, mesmo número em dois pins em `--releases`, rede sem limite de tempo, carimbo cru na saída e textos do grafo.
3. **Head `22e06ba209d9`, REPROVADO** (5, 1 bloqueante, criado pela cura anterior). O rc 1 queria dizer "não existe" e é também o rc genérico de falha: `python3` quebrado sumia com todos os adotantes, rc 0. O estado agora sai por palavra.
4. **Head `d392bf20494f`, REPROVADO** (4, 1 bloqueante em dois pontos, presentes desde a primeira versão). Erro de leitura do carimbo virava "sem-pin", e objeto corrompido no core virava "pin fora da história".
5. **Head `ec50629a406e`, REPROVADO** (5, 1 bloqueante). Objeto apagado ou pacote sem permissão ainda saía como "fora da história", rc 0. O medidor passou a exigir a leitura da história inteira da ponta. Curada junto uma regressão: carimbo 0444 estragava a medição do adotante seguinte.
6. **Head `93fc8841a0d2`, APROVADO** (0 bloqueantes, 3 limites novos). Conferido num core sadio com commit-graph, em worktree, em clone parcial e com `git replace`.
7. **Conferência de texto, head `a457ede4326a`, APROVADO** (2 ajustes, curados). Só o nó da bancada no grafo e a seção de mutantes mudaram depois do `93fc8841a0d2`; nenhuma linha de código.

## Mutantes

- Antes da 1ª passada: 34 plantados, 34 mortos, cada um no seu caso.
- Depois das curas: 65 plantados no head lido, fora da VPS (notebook, uid 1000, base verde, 583 s). **64 mortos e 1 sobrevivente, o nº 61.** É relato da sessão coordenadora: nem o autor nem o revisor leram o log. sha256 informado: `21760ecc0913ff39e5458d8a7e9f28f7acdb4175766bdb08163a126668f71456`.
- **Nº 61** (`[ "${prc}" -gt 1 ]` por `-gt 999` no `ops/adopter-versions.sh`, caso a13). Com o objeto corrompido o `prc` é 128: sem o primeiro ramo, ele também não entra no `-eq 1` e cai no `else`, onde o `rev-list` falha e o derivador dá rc 3. Os dois campos saem NÃO-MEDIDO do mesmo jeito.
  - Prova, só com o a13 isolado: limpo e com o mutante, a saída é idêntica (tabela, stderr e rc 3).
  - Não é equivalente no sentido estrito (achado do revisor): com um `git` que falha só de passagem no `rev-parse`, o mutante dá a resposta certa com rc 0, e o original diz NÃO-MEDIDO com rc 3. Está fora da fronteira, e o código não tem defeito. Para dano em disco, nenhuma diferença observada.
  - O caso não é vazio: com o defeito original de volta (`prc` diferente de 0 lido como "não existe"), o a13 reprova, com `pin-fora-da-história` e rc 0. Essa sonda foi manual, fora do `mutate-and-restore.sh`.

## Fronteira

Decisão da sessão coordenadora do core (2026-12-15), escrita também no cabeçalho do `ops/adopter-versions.sh`: o alvo é o adotante real e a adoção normal. Repositório git corrompido, permissão de arquivo quebrada e ferramenta do sistema quebrada (git, python3) ficam fora do alvo. Há casos para os que já se acharam, sem promessa de cobrir todos.

## Limites declarados

1. `info/grafts` no core: o aviso do git faz a linha sair NÃO-MEDIDO, rc 3. Erra para o lado seguro.
2. Tag no core com nome de ref ou de pin (`origin/main`, `deadbeefdead`): contagem ou versão errada, rc 0. Reproduzido; é artificial, e a cópia lida não tinha tag assim.
3. Pin de ramo lateral com objeto danificado sai como "fora da história", rc 0: a leitura nova só percorre a história da ponta. Por leitura.
4. O derivador chamado direto, com objeto apagado, dá rc 4 e o texto "fora da história". O emissor trata rc 4 como não medido.
5. Pin de 7 hex ambíguo sairia como "fora da história". Não reproduzido; sem colisão de 7 hex no core hoje.
6. "Atrás" usa a `origin/main` já buscada. A tabela mostra o sha dela; o `--tsv` não.
7. `ops/materialize-adopter.sh` não carimba `version:`, para a fixture não ler as portas pela rede. O revisor concordou.
8. Não medido por nenhuma passada: o `/meta:adopt` inteiro de ponta a ponta e um core ou adotante real danificado.

## Exceção registrada: o pré-voo local

A regra (SAC-1073) pede o pré-voo local verde no head antes da passada isolada. Nesta passada, por decisão da
sessão coordenadora do core (2026-12-15), a bancada completa do GitHub ficou no lugar dele:

- run: https://github.com/marciocar/onion-evolve/actions/runs/49668701259 (`workflow_dispatch`)
- lint completo no mesmo head: https://github.com/marciocar/onion-evolve/actions/runs/49668695460 (`workflow_dispatch`)
- head dos runs e da passada: `93fc8841a0d2e7d556adf012863030d95cde0819`
- motivo: a CPU da VPS foi limitada pelo provedor, e a bancada local está suspensa
- alcance: só liberar o refutador. O carimbo do pré-voo local não foi criado nem editado, e os gates de merge
  seguem como são.
