---
branch: feat/sac-1294-tm-local-fallback
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 78cc6bcb557416a2facfccb43b08c75fe348c5bc86e066d6d37d2033f533eae5
reviewed_code_sha256: cbba4f80ae87f8426367674948a4137f0898b5666ab338673bfe6dacc293464b
reviewed_head: 94fa56af4bf55818dbf04be484304d65c7e5d4fc
findings_total: 18
findings_real: 18
findings_blocking: 3
tokens: 0
duration_min: 21
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado, aberto pelo core em 3 passadas (e91b9f64a, 2babd393a, cdc7da655); outro leitor isolado releu o README (d751f95f0, 94fa56af4)
nota: "três passadas isoladas: e91b9f64a 10 achados (2 bloqueantes), 2babd393a 5 (1), cdc7da655 2 (0, aprovado), mais a releitura do README em d751f95f0 1 (0); 9 curados, os demais declarados como limite ou no SAC-1332; tokens não medido"
---

# Passada adversarial: `feat/sac-1294-tm-local-fallback`

## O que muda

O `tm.sh` grava no kg local quando o Linear recusa por cota (`item.create`, `hierarchy.subtask_create`, `comment.add`) e
sobe depois com `tm.sh sync`. O `linear.py` classifica a cota (`reason: quota`); o `quota-fallback.py` (novo) grava, lista
e envia; o portão de busca passa a ver os pendentes. Outro erro falha como antes.

## Achados

| Passada | Head | Achados | Reais | Bloqueantes | Duração | Resultado |
|---|---|---|---|---|---|---|
| 1ª | `e91b9f64a` | 10 | 10 | 2 | 7 min 47 s | reprovado |
| 2ª | `2babd393a` | 5 | 5 | 1 | 5 min 59 s | reprovado |
| 3ª | `cdc7da655` | 2 | 2 | 0 | cerca de 6 min | aprovado |
| releitura do README | `d751f95f0` | 1 | 1 | 0 | 1 min | frase do aviso de conflito imprecisa, trocada; aprovado em `94fa56af4` |

A releitura do README foi de outro leitor isolado, não do refutador das três passadas. Entre `cdc7da655` e `94fa56af4` só
o README mudou.

Bloqueantes, todos curados com caso e mutante:

1. Resposta perdida e edição local depois: o sync só marcava como enviado, e a edição se perdia com rc 0.
2. «NÃO foi gravado em lugar nenhum» podia ser falso: o card já estava no armazém, e quem repetia duplicava.
3. A cura do primeiro reenviava título e descrição juntos e apagava a edição feita no Linear no outro campo.

Curados também: trava da edição local sem mutante, mensagem de cota com texto a mais, registro de entrega ilegível sem o
caminho, conselho de conferência com o adapter kg morto no meio, e a frase sobre o `--team` e o `--state` perdidos.

Os 9 que não viraram código:

- 1ª passada: comentário pendente em card remoto fora do `item.read`; `KG-<n>` literal trocado pelo id remoto; repositório
  movido ou renomeado deixa pendentes órfãos; proteção só da pasta 0700 (limites); ciclo aberto com id local `KG-<n>`
  trava depois do sync (SAC-1332).
- 2ª passada: morte entre gravar o card e renomear a entrega; mensagem de cota que também fale em requisições (limites).
- 3ª passada: valor do Linear igual a um já enviado ou guardado não conta como edição; aviso de conflito sai uma vez só
  (limites).

## Mutantes

`task-manager-quota-fallback-bench.py`: 21/21 casos, 39/39 mutantes, cópia limpa verde (12/12 e 19/19 antes da passada).

## Limites declarados

- O Linear real não foi exercitado na recusa por cota nem na recusa do id repetido (o campo `id` vem do schema público).
- Só o Linear tem a queda local; `item.list` e `search.query` não mostram os pendentes.
- O comentário sobe com a hora do sync; o comentário pendente em card remoto não aparece no `item.read` dele.
- `KG-<n>` literal no texto é trocado pelo id remoto quando o card já subiu; o ainda não enviado sobe com o id local.
- Mover ou renomear o repositório deixa os pendentes órfãos na pasta antiga (`TM_LOCAL_ROOT` aponta para ela).
- A proteção de leitura é a da pasta 0700, não a de cada arquivo.
- Markdown reescrito pelo Linear, ou time cujo estado inicial não é Backlog, pode gerar conflito falso: aviso e cópia
  guardada, nunca perda. O texto que o Linear devolve a cada campo confirmado vira a base da comparação seguinte.
- Edição feita no Linear entre a leitura e o envio do mesmo sync não é vista.
- Valor do Linear igual a um já enviado ou já guardado não conta como edição.
- O aviso de conflito sai uma vez por valor guardado, na rodada que guardou a cópia; se o envio falhou nela, a rodada
  posterior que de fato sobrescreve não repete esse aviso nem lista esse campo em `conflicts` (sem outro conflito nem
  falha, sai rc 0 com `conflicts` vazio).
- Morte entre gravar o card e renomear a entrega perde o `--team` (e o `--state` que o kg não conhece) sem aviso.
- Mensagem que comece com «usage limit exceeded» cai para o local, mesmo que fale em requisições.
- Nenhum backup cobre `~/.local/state/onion/tm-local/`.
