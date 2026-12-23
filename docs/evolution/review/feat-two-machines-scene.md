---
branch: feat/two-machines-scene
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: pendente
reviewed_head: c649e1a609f42d06b877b53563bd45f0c4312e77
findings_total: 16
findings_real: 16
findings_blocking: 16
tokens: 609085
duration_min: 30
findings_fixed: 16
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "três refutadores isolados no notebook, só leitura: identidade dos postos (3 leituras), idade e leitura (4), segurança do envio (3); um quarto lê o commit final na VPS"
nota: "contagem só dos bloqueantes: 17 relatados, 16 distintos; tokens e minutos somam os três do notebook, sem o quarto"
---

# Passada adversarial: `feat/two-machines-scene`

## O que muda

- A cena mostra sessões de mais de uma máquina, cada uma no seu posto, com a idade da fonte dela.
- O notebook manda à VPS um retrato mínimo (repositório, classe, minutos parada) por SSH de saída, com chave presa a um
  recebedor. Nada se instala sozinho: chave, recebedor e agendador são atos do maestro, com ensaio e desfazer.

## Achados

Por revisor, bloqueantes em cada leitura, todos curados com caso e mutante:

1. Identidade dos postos: 4, 2, 0. Entre eles, `machine` com hífen dobrado e membros de mesmo slug.
2. Idade e leitura: 5, 2, 0, 0. Entre eles, o relógio adiantado, que também veio de outro revisor.
3. Segurança do envio: 3, 1, 0. Entre eles, o instalador que apagaria o `~/.ssh/config`.

## Mutantes

Guarda completa no notebook, na árvore 48abe2168ee5: rc 0 em 1601 s, 5805 verificações certas, 0 falhas, 0 pulos.
O rebase sobre a main não mudou nenhuma linha do código.

## Limites declarados

- A recusa do recado ambíguo só vale quando os dois repositórios de mesmo slug são membros (hoje, nenhum caso).
- A cópia do `~/.ssh/config` é a da primeira vez e pode ficar velha.
- Linha local descartada, porque a máquina tem fonte própria, não é contada.
- Hostname diferente do `machine` declarado vira posto à parte.
- Retrato com hora futura, parado no disco, volta a valer quando o relógio local a alcança (KG-vps-480); o recebedor
  recusa essa hora na entrada.
- Não medido: sshd, useradd e as três provas contra um servidor real. A bancada usa falsificações.
- Nenhuma cena em uso declara `machine` antes de a página 2D da fábrica entrar.
