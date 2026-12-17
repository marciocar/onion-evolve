---
branch: feat/sac-1244-card-node
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: adc818e3977e5ff384abb285b74b50f04096c1abcecd083d6c30338205e3937a
reviewed_code_sha256: ed78fee5f92fecc67cceb92d113ea6c5b062c5341469e40049886f058b99f596
reviewed_head: 75d2e5efa
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 1
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Passada isolada aberta pelo core (sessão dona) sobre o head 291bcf1cd, só leitura, com mandato de refutar: APPROVED, sem bloqueante; 6 limites (viraram o card SAC-1426) e 1 texto (o cabeçalho do card-node.py citava store/cards/sac-<n>.kg.yaml), corrigido."
nota: "tokens e duration_min 0 = não medido nesta sessão (a passada é do core). Depois da revisão entraram só o texto (cabeçalho do card-node.py e a ressalva da ACL no README) e o caso evil da bancada, sem mudar lógica."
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

Passada isolada do core sobre `291bcf1cd`: APPROVED, nenhum bloqueante.

- 1 texto, corrigido: o cabeçalho do `card-node.py` dizia `store/cards/sac-<n>.kg.yaml`; o código grava em
  `store/<card>/card.kg.yaml`.
- 6 limites, que viraram o card SAC-1426 (ver `## Limites declarados`).
- Pedido da revisão, cumprido só com teste: o caso `evil` (o provider devolve o id `../../evil`: o card nasce, o nó não, e
  nada se grava fora do armazém) e o mutante que tira o `CARD_RE.match(key)` do create, a única barreira contra gravar fora.

Depois da revisão entraram só o texto e o caso `evil`; nenhuma linha de lógica mudou.

Delta 291bcf1cd..75d2e5efa conferido pelo core por leitura (comentário, README e um caso de bancada, sem lógica de produção); a passada isolada leu 291bcf1cd.

## Mutantes

`task-manager-card-node-bench.py`: 22/22 casos verdes, 36/36 mutantes reprovados, cópia limpa verde (o 22º caso e o 36º mutante são o `evil` e o «id sem conferência», pedidos pela revisão). Entre os novos: a
bancada do ClickUp sem pasta própria (caso `real`, com HOME isca), o medidor que chama o env-check sem o arquivo de ambiente
(caso `worktree`), a busca sem os nós de card e sem o vizinho, o arquivo dos nós aberto (umask 022).

## Limites declarados

Os 6 limites da passada isolada estão no card SAC-1426. Os que esta sessão já declarava:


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
