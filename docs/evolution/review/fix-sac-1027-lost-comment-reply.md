---
branch: fix/sac-1027-lost-comment-reply
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: b1ce8e93ac3f193068102a200e74bd765fda3e23
findings_total: 18
findings_real: 18
findings_blocking: 8
tokens: 0
duration_min: 0
findings_fixed: 18
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitura isolada, pedida pelo core: reprovou a eeec8d64; a segunda reprovou a b1ce8e93; a terceira, só do delta, está pendente"
nota: "tokens e duração em 0 = não informados ao notebook; na 1ª, 5 bloqueantes, 4 mutantes vivos, a releitura truncada e o --id fora do corte de 200 caracteres; na 2ª, 3 bloqueantes, o 302, o token ecoado e 2 mutantes vivos"
---

# Passada adversarial: `fix/sac-1027-lost-comment-reply`

## O que muda

O rc 0 do card não se reproduz na main ee4650ab: com servidor de mentira que grava e some, e com um que corta a conexão,
os adaptadores do Linear e do ClickUp saem rc 1. O que existia, e muda:

- **A regra, por exclusão**: depois do envio, só a recusa clara do provedor ou a conexão que nem abriu contam como «não
  entrou». Toda outra falha é perda. No Linear, recusa é todo erro da lista com `extensions.type` numa lista fechada de sete,
  o `RATELIMITED` ou a cota; o texto da mensagem não decide, e o corpo manda no status, porque falha interna também vem em
  HTTP 400. No ClickUp, é o 4xx, menos 408, ou o erro dito no corpo.
- **Linear, todo comentário** (`comment.add`, o registro do `due_date.set` e o do `attachment.add`): cada envio leva um id
  novo. Na perda, o adaptador relê a issue por esse id, até quatro vezes, e diz se o comentário entrou (rc 0), se não
  aparece ou se não deu para confirmar (rc 1). O `--id` que repete sem duplicar vem nos 200 primeiros caracteres, porque
  quem chama corta o stderr ali. Releitura truncada também é «NÃO CONFIRMADO». No prazo e no anexo, a dúvida manda repetir
  só o comentário: repetir o comando gravaria o resto de novo.
- **O token não sai**: 302 não se segue, porque o urllib levava o `Authorization` ao outro host; e o erro que ecoa o token
  sai limpo no stderr, antes do corte de 500 caracteres.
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
só do delta, está pendente.

## Mutantes

Quarenta e três no Linear e dezenove no ClickUp, cada um preso ao caso dele. O caso do Linear tem um comentário antigo de texto
igual, que não pode contar como entrega.

## Limites declarados

- Não se sabe o que deu o rc 0 de 08/12. Um cano depois do comando é hipótese, não medida.
- O card pedia rc 2 no tempo esgotado. Ficou rc 1, que o contrato do `tm.sh` reserva ao erro do provedor; rc 2 é uso.
- O ClickUp não relê: não foi achado um id escolhido por quem chama, e texto igual não prova a entrega.
- As outras escritas do Linear (`item.create`, `item.update`) seguem com rc 1 sem dizer que podem ter entrado.
- `graphql error` fica fora da lista de recusas, por decisão do core: uma recusa com esse tipo relê à toa, e não duplica.
- O upload do arquivo (PUT na URL assinada, sem token) não relê: se ele falhar, o comentário nem é tentado.
- Quem passa `--id` (o `tm.sh sync`) não ganha a releitura: cuida da própria repetição.
- A releitura foi provada contra o Linear falso, não contra o real.
