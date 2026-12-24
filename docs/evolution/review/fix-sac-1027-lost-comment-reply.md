---
branch: fix/sac-1027-lost-comment-reply
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: eeec8d64b287528dc9df1eb288183dc08b85df11
findings_total: 11
findings_real: 11
findings_blocking: 5
tokens: 0
duration_min: 0
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitura isolada, pedida pelo core: reprovou a eeec8d64; a segunda, só do delta, está pendente"
nota: "tokens e duração em 0 = não informados ao notebook; achados: 5 bloqueantes, 4 mutantes vivos, a releitura truncada e o --id fora do corte de 200 caracteres"
---

# Passada adversarial: `fix/sac-1027-lost-comment-reply`

## O que muda

O rc 0 do card não se reproduz na main ee4650ab: com servidor de mentira que grava e some, e com um que corta a conexão,
os adaptadores do Linear e do ClickUp saem rc 1. O que existia, e muda:

- **A regra, por exclusão**: depois do envio, só a recusa clara do provedor (4xx, menos 408; erro no corpo) ou a conexão que
  nem abriu contam como «não entrou». Toda outra falha é perda.
- **Linear, `comment.add`**: cada envio leva um id novo. Na perda, o adaptador relê a issue por esse id, até quatro vezes, e
  diz se o comentário entrou (rc 0), se não aparece ou se não deu para confirmar (rc 1). O `--id` que repete sem duplicar vem
  nos 200 primeiros caracteres, porque quem chama corta o stderr ali. Releitura truncada também é «NÃO CONFIRMADO».
- **ClickUp**: na perda, uma frase que diz que a escrita pode ter entrado, também nos 200 primeiros caracteres.
- **Resposta estragada** (HTML, vazia, cortada, bytes que não são texto, corpo do erro cortado): nenhuma dá mais traceback.
- **Endereço de teste malformado** (`TM_LINEAR_ENDPOINT`, `TM_LINEAR_UPLOADS_BASE`, `TM_CLICKUP_ENDPOINT`): era ignorado
  calado, e o teste ia ao serviço real. Agora casa inteiro ou sai rc 2 antes da rede, espaço e quebra de linha inclusos.

Aconteceu nesta investigação: faltou a barra final no endereço, e duas chamadas saíram para o Linear real com a chave
«falsa». Resposta 401, nada gravado.

## Achados

Primeira leitura (`eeec8d64`, do core): REPROVADO, cinco bloqueantes, todos confirmados e curados acima: a releitura com
resposta ilegível saía sem o id e a repetição duplicava; o envio com resposta ilegível nem relia; o corpo do erro cortado dava
traceback nos dois; 502, 504 e 200 sem JSON no ClickUp não diziam a dúvida; espaço e quebra de linha passavam no endereço.
Quatro mutantes que ela deixou vivos ganharam caso. A segunda leitura, só do delta, está pendente.

## Mutantes

Vinte e três no Linear e quatorze no ClickUp, cada um preso ao caso dele. O caso do Linear tem um comentário antigo de texto
igual, que não pode contar como entrega.

## Limites declarados

- Não se sabe o que deu o rc 0 de 08/12. Um cano depois do comando é hipótese, não medida.
- O card pedia rc 2 no tempo esgotado. Ficou rc 1, que o contrato do `tm.sh` reserva ao erro do provedor; rc 2 é uso.
- O ClickUp não relê: não foi achado um id escolhido por quem chama, e texto igual não prova a entrega.
- As outras escritas do Linear (`item.create`, `item.update`) seguem com rc 1 sem dizer que podem ter entrado. `attachment.add`
  num comentário e `due_date.set` também criam comentário, sem id próprio nem releitura.
- Quem passa `--id` (o `tm.sh sync`) não ganha a releitura: cuida da própria repetição.
- A releitura foi provada contra o Linear falso, não contra o real.
