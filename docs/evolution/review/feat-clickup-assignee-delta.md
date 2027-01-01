---
branch: feat/clickup-assignee-delta
pr: pendente
date: 2027-01-01
reviewed_diff_sha256: 9cf15b0c8f2fb95824628235aac08560bf8ee607e0e24e1a64d0e486d6406f45
reviewed_code_sha256: 9224233b0fd2dcdb5c468abc1053d51e8a56e9b37b3ee188e62c85bddf61bc8a
reviewed_head: afeca843fa44d6b8854a50c765d70fc83716a50b
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 0
duration_min: 0
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitor isolado (subagente não-fork) que não escreveu o código, em duas leituras"
nota: "tokens e duration_min = 0: não medidos. O leitor aprovou o e8bf8d232; depois dele entraram só a frase de limite que ele ditou, no clickup-executavel.md, e a volta do tm.sh ao texto da main (era um comentário de uso). Nenhuma linha de código mudou."
---

# Passada adversarial: `feat/clickup-assignee-delta`

## O que muda

No ClickUp, `tm.sh assignee.set` ganha `--add` e `--remove`, repetíveis, que mudam só as pessoas citadas; sem eles, a
substituição de antes não muda. `tm.sh search.query --open-only` não devolve tarefa concluída (tipos done e closed).

## Achados

- **Bloqueante, curado:** a releitura cobrava só quem foi no PUT. Se outra pessoa mudasse um citado entre a leitura e o
  PUT, o verbo dizia `verified` com o resultado errado. Agora cobra todos os citados e sai rc 1.
- **Curados:** opção repetida sem caso; `status` em texto derrubava a busca; comentário que afirmava o não medido; docs
  sem as opções novas.
- **Limites, abaixo:** ex-membro no `--remove`; `--open-only` citado só no TSV de capacidades e na mensagem de uso.

## Mutantes

Treze novos, todos reprovam: dez no `assignee.set` e três na busca. Bancadas: pessoas 52 casos e 63 mutantes; ClickUp 33
casos e 49 mutantes.

## Limites declarados

- `--remove` só acha quem ainda é membro do workspace: com ex-membro, sai rc 1 sem escrever.
- Nada foi medido no ClickUp real: o core não tem chave. O servidor é o falso das bancadas.
