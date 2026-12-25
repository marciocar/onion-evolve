---
branch: fix/sac-1027-lost-comment-reply
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: beceecd272598a78af6156ee37401f142b9e699e58dec8704e568453b3f3f6aa
reviewed_code_sha256: 480ec77366aa78e6b7d60a8d0a4ca5e92a254a407f3e726b6b4d993ea97c7d36
reviewed_head: 263a0ebcbdc94a5958ac127985d357361fb2d30d
findings_total: 33
findings_real: 33
findings_blocking: 13
tokens: 216178
duration_min: 32
findings_fixed: 31
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitura isolada, cinco rodadas: quatro reprovaram, a quinta aprovou"
nota: "tokens e minutos somam as rodadas 3 a 5; os das duas primeiras, do core, não foram informados. Depois da quinta só a bancada ganhou dois casos, pedidos por ela"
---

# Passada adversarial: `fix/sac-1027-lost-comment-reply`

## O que muda

O rc 0 do card não se reproduz na main ee4650ab: com servidor de mentira que grava e some, e com um que corta a conexão,
os adaptadores do Linear e do ClickUp saem rc 1. O que existia, e muda:

- **A regra, por exclusão**: depois do envio, só a recusa clara do provedor ou a conexão que nem abriu contam como «não
  entrou». Toda outra falha é perda. No Linear, recusa é todo erro da lista com `extensions.type` numa lista fechada de sete,
  o `RATELIMITED` ou a cota; o texto da mensagem não decide, e o corpo manda no status, porque falha interna também vem em
  HTTP 400. Um 4xx sem `errors` legível só é recusa em 401, 403 e 429. No ClickUp, é o 4xx, menos 408, ou o erro dito no corpo.
- **Linear, todo comentário** (`comment.add`, o registro do `due_date.set` e o do `attachment.add`): cada envio leva um id
  novo. Na perda, o adaptador relê a issue por esse id, até quatro vezes, e diz se o comentário entrou (rc 0), se não
  aparece ou se não deu para confirmar (rc 1). O `--id` que repete sem duplicar vem nos 200 primeiros caracteres, porque
  quem chama corta o stderr ali. Releitura truncada também é «NÃO CONFIRMADO». No prazo e no anexo, a dúvida manda repetir
  só o comentário: repetir o comando gravaria o resto de novo.
- **O token não sai**: 302 não se segue, porque o urllib levava o `Authorization` ao outro host; e o erro que ecoa o token
  sai limpo no stderr, antes de qualquer corte. Chave com quebra de linha no fim funciona; com espaço ou quebra no meio é recusada
  sem rede e sem aparecer. O prefixo `Bearer`, de quem usa token OAuth, segue aceito.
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
Quatro mutantes que ela deixou vivos ganharam caso.

Segunda leitura (`b1ce8e93`, do core): REPROVADO, três bloqueantes, todos curados acima: falha interna sem a palavra
«internal» passava por recusa; `due_date.set` e `attachment.add` mandavam comentar de novo na dúvida; `errors` fora de forma
dava traceback. Junto, o 302 que levava o token, o token ecoado no erro e dois mutantes vivos no ClickUp. A terceira leitura,
a seguir.

Terceira leitura (`0041e95a`): REPROVADO, quatro bloqueantes, todos curados: o erro fora de forma era cortado antes de limpar o
token; a chave com quebra de linha saía inteira na mensagem do http.client; um 4xx sem `errors` passava por recusa; a queda no
envio do arquivo e a forma de texto davam traceback.

Quarta: REPROVADO, um bloqueante nascido da cura: a validação da chave recusava o token OAuth com `Bearer`. Quinta: APROVADO, com
dois casos a mais pedidos para a bancada, já incluídos.

## Mutantes

Cada mutante é preso ao caso dele, e todos mordem: a contagem sai na última linha de cada bancada. O caso do Linear tem um comentário antigo de texto
igual, que não pode contar como entrega.

## Limites declarados

- Não se sabe o que deu o rc 0 de 08/12. Um cano depois do comando é hipótese, não medida.
- O card pedia rc 2 no tempo esgotado. Ficou rc 1, que o contrato do `tm.sh` reserva ao erro do provedor; rc 2 é uso.
- O ClickUp não relê: não foi achado um id escolhido por quem chama, e texto igual não prova a entrega.
- As outras escritas do Linear (`item.create`, `item.update`) seguem com rc 1 sem dizer que podem ter entrado.
- `graphql error` fica fora da lista de recusas, por decisão do core: uma recusa com esse tipo relê à toa, e não duplica.
- O upload do arquivo (PUT na URL assinada, sem token) não relê: se ele falhar, o comentário nem é tentado.
- Repetir com `--id` um comentário que já entrou devolve o erro de id repetido do provedor, sem dizer que ele já está lá.
- A conexão recusada conta como «não entrou» por leitura do código: a bancada não a exercita. O erro ali seria reler à toa.
- Quem passa `--id` (o `tm.sh sync`) não ganha a releitura: cuida da própria repetição.
- A releitura foi provada contra o Linear falso, não contra o real.
