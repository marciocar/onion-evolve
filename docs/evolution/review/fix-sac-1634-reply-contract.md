---
branch: fix/sac-1634-reply-contract
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 1ad87728b9b58fe61d979654f3eba3d2cdefd98f31fc5bbb7fd595e8d564add7
reviewed_code_sha256: 3a0ea9d70f808ecbfe2aa6b747d10809ed3ceb6c32533f7e4428f24d3b58c031
reviewed_head: 7bb618636165eb29cf75d313fb05dc7f74f53c7a
findings_total: 12
findings_real: 12
findings_blocking: 4
tokens: 287373
duration_min: 12
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, duas leituras: a primeira reprovou, a segunda aprovou a cura"
nota: "a segunda leitura foi no commit de antes do rebase; o código é o mesmo, conferido pela identidade do código"
---

# Passada adversarial: `fix/sac-1634-reply-contract`

## O que muda

O registro malformado e a pasta sem acesso saem com rc 4 e JSON; a resposta única tem caso de corrida; o emoji composto passa e o texto
invisível não; o ack tardio não troca o `expired`; e os mutantes da família `session_signal` rodam em paralelo.

## Achados

1ª leitura, REPROVADO, quatro bloqueantes: data fora da forma exata e aninhamento fundo ainda davam traceback; o ack dado no prazo podia
virar `expired` para sempre depois de uma leitura cortada da campainha; e a KB prometia recusar invisíveis que passavam. Todos curados,
cada um com caso e mutante. Mais dois não bloqueantes curados: o `status` não espera a trava, e a raiz do registro tem de ser absoluta.

2ª leitura, APROVADO, com as listas do Unicode instaladas na máquina: 0 de 1.468 sequências ZWJ recusadas.

## Mutantes

Os 109 da família morrem pelo caso que os nomeia, em 3 min 42 s.

## Limites declarados

- Variantes de ideograma, seletores do mongol e o espaço em braille recusam: guardariam texto escondido. O erro é visível.
- As bandeiras feitas com tags (Inglaterra, Escócia e Gales), o ZWNJ do persa e o ZWJ do hindi seguem recusados, como antes.
- Códigos ainda não atribuídos pelo Unicode passam; a lista de invisíveis é a `BLANK` do script.
- O ZWJ confere a forma, não a lista de sequências do Unicode.
- Um registro feito à mão com milhares de níveis é aceito e cresce no disco; a pasta é 0700, e o `send` não escreve assim.
- O ack sem hora conta como dado no prazo se ninguém consultou o `status` antes de o arquivo ir para `_processed/`.
- `--until` com um caso que não existe roda todos e sai com rc 0; na família isso é falha do mutante.
