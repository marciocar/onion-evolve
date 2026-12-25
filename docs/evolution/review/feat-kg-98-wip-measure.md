---
branch: feat/kg-98-wip-measure
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: fdd1af60679ed90e72ddf5ea041219d9fabe164a57db2ca3544541b7b1c67e03
reviewed_code_sha256: 32a947ff2e72399b5a3fc5dbdcde170a493ea85ba666771fe048a1a73e406ba2
reviewed_head: 00a60475371fb34f5a5c7e2748d6e30eff695588
findings_total: 3
findings_real: 3
findings_blocking: 1
tokens: 300018
duration_min: 13
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois refutadores isolados: um leu a medida inteira (REPROVADO, 1 bloqueante), o outro só o delta da cura (APROVADO)"
nota: "as leituras foram no be9836ea e no f5becc02; o rebase sobre a main nova manteve o código idêntico, conferido por hash"
---

# Passada adversarial: `feat/kg-98-wip-measure`

## O que muda

O pulso da batuta passa a medir os cards em andamento por dono (KG-98, primeira parte da decisão de 18/12): total, quantos sem atualização há
mais de 7 dias e o mais antigo. Só informa: não há limite, não recusa, não entra no sha do estado e não acorda a batida.

- `baton-pulse.sh`: uma leitura a mais do provedor por batida, com cache próprio de 300 s, somada ao armazém local sem repetir card. Tipo novo
  `wip` no `--tsv` (mesmas colunas), seção no `--markdown`, uma linha no `--quiet`.
- `adapter_baton_pulse.py`: a lista de tipos da cena ganha `wip`, porque a bancada dela exige a mesma lista do pulso.
- `baton.md`: o que a seção mede, e que ainda não há limite.

Linha de base medida em 25/12: 35 cards em andamento, 28 do core. Depois da triagem do mesmo dia: 11, com 4 do core.

## Achados

1. **(bloqueia, curado)** Provedor fora do ar com o armazém local vazio dava «0 card(s)» no `--tsv`. Agora, zero card com qualquer lacuna sai NÃO
   MEDIDO, com a coluna vazia; zero com as duas fontes lidas continua sendo zero medido. Caso (wip6b).
2. **(não bloqueia, curado)** `updatedAt` à frente do relógio virava «0 d». Acima de 10 minutos de folga, sai «sem data válida». Caso (wip5b).
3. **(não bloqueia, declarado)** Item malformado na resposta do provedor some da conta. Ver os limites.

## Mutantes

Cada caso (wip1) a (wip7b) tem mutante, e todos morreram: 12 pares na bancada `baton_pulse`. Família inteira no notebook, no código revisado:
`baton_pulse` 591 passaram e 0 falhou; `scene` 525 passaram e 0 falhou.

## Limites declarados

- «Sem atualização» usa o `updatedAt` do provedor: qualquer edição no card, até automática, zera a conta.
- «Em andamento» é o tipo `started` e inclui o estado de revisão.
- Item que não é objeto, ou com `state` em texto, não é contado nem dito. Os dois adapters que hoje listam cards devolvem objeto.
- Se a leitura do backlog falhou na batida, a dos cards em andamento não é tentada, e isso sai como lacuna.
- ClickUp, Jira, Asana e Zoho não têm o verbo de listar: neles a medida sai NÃO MEDIDO.
