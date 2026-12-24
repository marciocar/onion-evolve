---
branch: fix/kg-vps-634-scene-idle-not-owner
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: e031da370e2d08a2d94e67d391eed28211251b394f4a65d393e653cdaaccaf1e
reviewed_code_sha256: f73d6fda7f246c269a284219210cf3cac414d5fe6356964948c653e9bf25e662
reviewed_head: 2df88fe6fc17fde94bb821b794b94b10d9966c47
findings_total: 7
findings_real: 7
findings_blocking: 3
tokens: 302019
duration_min: 3
findings_fixed: 5
verdict: APPROVED
elenxo: true
reviewer: refutador isolado, duas rodadas; a 1ª reprovou, a 2ª releu do zero e aprovou
nota: "a leitura foi na árvore antes do commit. Depois da 2ª rodada mudaram duas mensagens do scene_lint.py, dois guias e a âncora de um mutante antigo (server-hung); o refutador não releu esse delta. Tokens são a soma dos dois avisos do harness."
---

# Passada adversarial: `fix/kg-vps-634-scene-idle-not-owner`

## O que muda

O maestro abriu um posto que dizia «Precisa de você: fila pronta» e não achou questão: a classe ociosa com fila levava a
um estado com `next.who=you`. Agora o servidor da cena acende o posto a partir dos pedidos abertos do `calls`
(`project(..., seats=)` e `light()`), com uma frase só, sem tipo, repo, número nem texto do pedido. O lint ganha
`owner-state-from-measure` e `idle-state-as-working`. O rótulo da pergunta sai sem a chave na frente.

## Achados

Primeira rodada, REPROVED:

1. (blocking) O adaptador chega ao estado `absent` sem `map` nem `default_state`, e o lint não o conferia: a cena passava e o
   posto chamava o dono sem pedido. Curado: qualquer estado declarado com `who: you` reprova.
2. (blocking) `default_state` com `who: agent` passava, e sessão ociosa ou fora do ar saía como «Trabalhando agora». Curado:
   a regra cobre também `default_state`, `absent` e `unmeasured`.
3. (blocking) Com vários atores no posto, acendia o primeiro vivo, e não o do repo do pedido, nem só os desta máquina. Curado:
   acende o ator do repo do pedido, desta máquina.
4. (non-blocking) Sem retrato, o core acende o ator e a factory zera o ator mas copia o total. Fica como limite.

Segunda rodada, APPROVED:

5. (non-blocking) A mensagem do lint mandava declarar `next.who=you`, que agora sempre reprova. Curado nas duas mensagens e no
   guia.
6. (non-blocking) O guia dizia que o adaptador marca `needs_you` e soma o total. Curado: é o servidor.
7. (non-blocking) O mutante do caso `light-twice` soma 2 em vez de 1, o que qualquer caso `light` pegaria: ele não prova a
   deduplicação de dois pedidos no mesmo ator. Fica como limite; a deduplicação vem do conjunto.

Curados: 1, 2, 3, 5 e 6.

## Mutantes

- Lint: sete cenas novas reprovam só com o código esperado, e cada mutante sem a conferência deixa passar a mesma cena.
- `calls`: os casos `ask-label`, `light`, `light-stale`, `light-live`, `light-twice`, `light-repo`, `light-machine` e
  `server-light` passam, e os mutantes deles reprovam.
- `station` dos itens, novo contra antigo: 36.000 comparações em cenas sorteadas, 0 divergências.

## Limites declarados

- Cena fora do repo que declare `who: you` num estado deixa de subir: o servidor sai com rc 1. As cenas vivas têm de passar
  pelo lint novo antes do reinício.
- Repo com atores em dois postos não acende nenhum: o item já saía sem posto, e a mesa o lista.
- Não medidos pelo refutador: a suíte inteira, navegador, WebGL e a factory em execução.
- O delta posterior à 2ª rodada (duas mensagens do lint, os guias e a âncora do mutante `server-hung`) foi lido pelo core, que
  vai mesclar, e não por um refutador isolado: nada a corrigir.
