---
branch: fix/sac-1027-lost-comment-reply
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: pendente
findings_total: 0
findings_real: 0
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: NO_FINDINGS
elenxo: false
reviewer: "a leitura isolada é do core; este resíduo nasce antes dela"
nota: "0 = não medido: a passada isolada ainda não rodou"
---

# Passada adversarial: `fix/sac-1027-lost-comment-reply`

## O que muda

O rc 0 do card não se reproduz na main ee4650ab: com servidor de mentira que grava e some, e com um que corta a conexão,
os adaptadores do Linear e do ClickUp saem rc 1. O que existia, e muda:

- **Linear, `comment.add`**: cada envio leva um id novo. Se a resposta se perde, o adaptador relê a issue por esse id e diz
  se o comentário entrou (rc 0), se não aparece ou se não deu para confirmar (rc 1, com o `--id` que repete sem duplicar).
- **ClickUp**: a queda depois do envio saía como 40 linhas de erro cru. Agora é uma frase, que diz que a escrita pode ter entrado.
- **Endereço de teste malformado** (`TM_LINEAR_ENDPOINT`, `TM_LINEAR_UPLOADS_BASE`, `TM_CLICKUP_ENDPOINT`): era ignorado
  calado, e o teste ia ao serviço real. Agora sai rc 2 antes da rede.

Aconteceu nesta investigação: faltou a barra final no endereço, e duas chamadas saíram para o Linear real com a chave
«falsa». Resposta 401, nada gravado.

## Achados

Pendente da leitura isolada.

## Mutantes

Seis no Linear e três no ClickUp, cada um preso ao caso dele. O caso do Linear tem um comentário antigo de texto igual, que não
pode contar como entrega.

## Limites declarados

- Não se sabe o que deu o rc 0 de 08/12. Um cano depois do comando é hipótese, não medida.
- O card pedia rc 2 no tempo esgotado. Ficou rc 1, que o contrato do `tm.sh` reserva ao erro do provedor; rc 2 é uso.
- O ClickUp não relê: não foi achado um id escolhido por quem chama, e texto igual não prova a entrega.
- As outras escritas do Linear (`item.create`, `item.update`) seguem com rc 1 sem dizer que podem ter entrado.
- Quem passa `--id` (o `tm.sh sync`) não ganha a releitura: cuida da própria repetição.
- A releitura foi provada contra o Linear falso, não contra o real.
