---
branch: feat/sac-1244-card-node
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: 0
findings_real: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: "passada isolada ainda não feita: os zeros são não medido, e verdict, elenxo e reviewer ficam para o refutador que o core abre"
---

# Passada adversarial: `feat/sac-1244-card-node`

## O que muda

Todo card nasce com nó no grafo (SAC-1244). O `tm.sh` (`item.create`, `hierarchy.subtask_create`) chama o
`card-node.py`, que grava um grafo por card FORA do repo, em `~/.local/state/onion/card-nodes/<repo>-<hash>/store/<card>/card.kg.yaml`,
com arestas para o `--related`, a mãe e o `--node <arquivo.kg.yaml#ID>`. Nó do `--node` que não existe sai rc 1 sem criar
card; nó que falha depois do card criado sai rc 0 com aviso e a cura. `status.transition` fecha, cancela ou reabre o nó; o
card local por cota (KG-n) recebe as arestas no próprio grafo e o `sync` as leva ao id remoto. O `card-node.py measure`
conta os abertos com nó, com catraca (o número sem nó só cai), numa linha do pulso da batuta, sem bloquear. A busca de
antes de abrir (`create-search-gate.py`) lê os nós de card. O importador dos antigos só roda em dry-run nesta entrega.

Nesta rodada: um armazém do kg_store por card (custo plano: 27 a 57 ms por gravação com 1 a 560 nós; antes +0,43 s com
~280); toda bancada do `tm.sh` com pasta própria para os nós; o medidor lê o provider onde o `tm.sh` lê (numa worktree ele
vinha «worktree-sem-env» e os cards locais saíam da conta, calados); remedição real com a regra e a hora no grafo
(`E_CARD_NODE_REMEASURED_1217`: 51 de 261 abertos com nó, 210 sem, em 2026-12-17T00:47Z).

## Achados

Passada isolada pendente: o core abre o refutador sobre o head deste resíduo.

## Mutantes

`task-manager-card-node-bench.py`: 21/21 casos verdes, 35/35 mutantes reprovados, cópia limpa verde. Entre os novos: a
bancada do ClickUp sem pasta própria (caso `real`, com HOME isca), o medidor que chama o env-check sem o arquivo de ambiente
(caso `worktree`), a busca sem os nós de card e sem o vizinho, o arquivo dos nós aberto (umask 022).

## Limites declarados

- **`store/` nasce 0755 na máquina real.** As pastas de estado do usuário têm ACL padrão, que vence o umask 077 do
  `card-node.py`. A barreira é a raiz `<repo>-<hash>/`, que o código força a 0700 com `chmod`. A bancada confere 0700/0600
  só em pasta temporária, sem ACL.
- **Mutante removido: «provider ilegível vale».** A linha que recusa provider fora da lista não tem caso que a isole: com o
  mesmo arquivo de ambiente o `tm.sh` também recusa, e a medição já sai NÃO MEDI por ele. Fica como defesa em
  profundidade, declarada no docstring do `provider_name`.
- Os nós ficam só nesta máquina, sem backup e fora do `kg-corpus-grep`.
- O 27 de 243 da linha de base do critério não se reproduz pela regra fixada; a leitura de 7 dias compara com 51 de 261.
- O `import-triage --apply` dos 210 sem nó espera a amostra do maestro.
- A subtarefa do ciclo (KG-50) nasceu local por cota do Linear e espera o `tm.sh sync`.
